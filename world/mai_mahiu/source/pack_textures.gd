extends SceneTree
## Packs the ambientCG sets the way Terrain3D wants them: colour + height and GL normal + roughness,
## with their colours pulled together so that they read as one place.
## godot --headless --path . --script res://world/mai_mahiu/source/pack_textures.gd -- <folder of sets>

const OUT: String = "res://world/mai_mahiu/textures"
const SIZE: int = 1024
## name: [ambientCG set, wanted average colour, how far to pull towards it]
const SETS: Array[Array] = [
	["hardpack", "Ground103", Color8(146, 96, 66), 0.85],
	["murram", "Ground085", Color8(132, 76, 50), 0.85],
	["gravel", "Gravel032", Color8(146, 116, 90), 0.8],
	["litter", "Ground106", Color8(104, 108, 56), 0.85],
	["rock_wall", "Rock061", Color8(160, 122, 88), 0.9],
	["tarmac", "Asphalt025C", Color8(68, 66, 64), 0.85],
	["dust", "Ground079S", Color8(170, 134, 100), 0.85],
	["rock_ledge", "Rock049", Color8(170, 132, 94), 0.85],
]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(OUT)
	for entry: Array in SETS:
		var id: String = entry[1]
		var folder: String = args[0].path_join(id)
		var colour: PackedByteArray = _bytes(folder, id, "Color")
		var shade: PackedByteArray = _bytes(folder, id, "AmbientOcclusion")
		var height: PackedByteArray = _bytes(folder, id, "Displacement")
		var normal: PackedByteArray = _bytes(folder, id, "NormalGL")
		var rough: PackedByteArray = _bytes(folder, id, "Roughness")
		var mean := Vector3.ZERO
		var low: int = 255
		var high: int = 0
		for i: int in SIZE * SIZE:
			mean += Vector3(colour[i * 4], colour[i * 4 + 1], colour[i * 4 + 2])
			low = mini(low, height[i * 4])
			high = maxi(high, height[i * 4])
		mean /= float(SIZE * SIZE)
		var wanted: Color = entry[2]
		var gain: Vector3 = Vector3.ONE.lerp(
				Vector3(wanted.r8, wanted.g8, wanted.b8) / mean, entry[3])
		for i: int in SIZE * SIZE:
			var at: int = i * 4
			var ao: float = lerpf(1.0, shade[at] / 255.0, 0.5) * 1.06
			colour[at] = clampi(int(colour[at] * gain.x * ao), 0, 255)
			colour[at + 1] = clampi(int(colour[at + 1] * gain.y * ao), 0, 255)
			colour[at + 2] = clampi(int(colour[at + 2] * gain.z * ao), 0, 255)
			colour[at + 3] = (height[at] - low) * 255 / maxi(high - low, 1)
			normal[at + 3] = rough[at]
		_save(colour, "%s_albedo" % entry[0])
		_save(normal, "%s_normal" % entry[0])
		print("packed ", entry[0])
	_canopy()
	quit()


## A stand-in for the plants' top-down picture of the bush: rounded crowns in mid and deep greens,
## tiling every 32 m. Replace the two canopy files with real ones of the same size and packing.
func _canopy() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var colour := PackedByteArray()
	var normal := PackedByteArray()
	var height := PackedFloat32Array()
	var shade := PackedFloat32Array()
	height.resize(SIZE * SIZE)
	shade.resize(SIZE * SIZE)
	shade.fill(0.6)
	for n: int in 1500:
		var cx: int = rng.randi_range(0, SIZE - 1)
		var cz: int = rng.randi_range(0, SIZE - 1)
		var radius: int = rng.randi_range(14, 58)
		var tone: float = rng.randf_range(0.7, 1.25)
		var lift: float = rng.randf_range(0.5, 1.0) * radius / 58.0 + 0.25
		for dz: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var q: float = 1.0 - float(dx * dx + dz * dz) / float(radius * radius)
				if q <= 0.0:
					continue
				var i: int = posmod(cz + dz, SIZE) * SIZE + posmod(cx + dx, SIZE)
				var h: float = lift * sqrt(q)
				if h > height[i]:
					height[i] = h
					shade[i] = tone
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.09
	var leaves: PackedByteArray = noise.get_seamless_image(SIZE, SIZE).get_data()
	colour.resize(SIZE * SIZE * 4)
	normal.resize(SIZE * SIZE * 4)
	for z: int in SIZE:
		for x: int in SIZE:
			var i: int = z * SIZE + x
			var leaf: float = leaves[i] / 255.0
			var light: float = shade[i] * (0.55 + 0.6 * height[i]) * (0.7 + 0.6 * leaf)
			var green: Color = Color8(46, 62, 30).lerp(Color8(88, 108, 44), clampf(shade[i] - 0.6, 0.0, 1.0))
			colour[i * 4] = clampi(int(green.r8 * light), 0, 255)
			colour[i * 4 + 1] = clampi(int(green.g8 * light), 0, 255)
			colour[i * 4 + 2] = clampi(int(green.b8 * light), 0, 255)
			colour[i * 4 + 3] = clampi(int(height[i] * 200.0), 0, 255)
			var east: float = height[z * SIZE + (x + 3) % SIZE] - height[z * SIZE + (x - 3 + SIZE) % SIZE]
			var south: float = height[((z + 3) % SIZE) * SIZE + x] - height[((z - 3 + SIZE) % SIZE) * SIZE + x]
			var facing: Vector3 = Vector3(-east * 4.0, south * 4.0, 1.0).normalized()
			normal[i * 4] = int(facing.x * 127.0 + 128.0)
			normal[i * 4 + 1] = int(facing.y * 127.0 + 128.0)
			normal[i * 4 + 2] = int(facing.z * 127.0 + 128.0)
			normal[i * 4 + 3] = 235
	_save(colour, "canopy_albedo")
	_save(normal, "canopy_normal")


func _bytes(folder: String, id: String, map: String) -> PackedByteArray:
	var image: Image = Image.load_from_file(folder.path_join("%s_2K-JPG_%s.jpg" % [id, map]))
	image.convert(Image.FORMAT_RGBA8)
	image.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	return image.get_data()


func _save(data: PackedByteArray, name: String) -> void:
	var path: String = OUT.path_join(name + ".webp")
	Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, data).save_webp(path, true, 0.8)
	if not FileAccess.file_exists(path + ".import"):
		var file: FileAccess = FileAccess.open(path + ".import", FileAccess.WRITE)
		file.store_string("[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[params]\n\n"
				+ "compress/mode=2\ncompress/high_quality=true\ncompress/normal_map=2\n"
				+ "mipmaps/generate=true\ndetect_3d/compress_to=0\n")
