class_name MarketDress
extends RefCounted
## What makes somebody of the story known from ten metres, over the clothes of a Person: a kanga
## headscarf, a bright top and a printed wrap, or a straw hat. All made here out of what there is.

const KANGA := Rect2(0.0, 0.75, 0.25, 0.25) ## the first printed cloth, of the market's picture
## The part of a clothes picture that is the skirt or the trousers, in 512ths, of build_people.py.
const BELOW: Dictionary = {"woman2": Rect2i(0, 85, 405, 198), "man7": Rect2i(28, 0, 380, 304)}

static var _print: Image
static var _made: Dictionary = {}


## who: which dress, "market" or "boatman".
static func dress(person: Person, who: String) -> void:
	var skeleton: Skeleton3D = person._skeleton
	if who == "market":
		# No figure of the town wears this turquoise: from afar it is hers alone.
		_cloth(person, Color(0.02, 0.72, 0.64), true)
		var hair := skeleton.get_node_or_null(^"Hair") as MeshInstance3D
		if hair != null:
			hair.visible = false
		_scarf(skeleton)
		_older(skeleton)
	elif who == "boatman":
		_cloth(person, Color(0.16, 0.42, 0.62), false)
		_hat(skeleton)


## Copies of the pictures are unpacked here, never the pictures: others use them too.
static func _kanga() -> Image:
	if _print == null:
		var whole: Image = (load(MarketAtlas.DIR + "goods_colour.webp") as Texture2D).get_image().duplicate()
		if whole.is_compressed():
			whole.decompress()
		whole.convert(Image.FORMAT_RGB8)
		var side: float = whole.get_width()
		_print = whole.get_region(Rect2i(Vector2i(KANGA.position * side), Vector2i(KANGA.size * side)))
	return _print


## The clothes' picture again: the top in `top`, and below in the print or as it was.
static func _cloth(person: Person, top: Color, printed: bool) -> void:
	var clothes := person._skeleton.get_node(^"Clothes") as MeshInstance3D
	var called: String = person.looks_like
	if not _made.has(called):
		var image: Image = (load(Person.DIR + called + "_clothes.jpg") as Texture2D).get_image().duplicate()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGB8)
		var unit: float = image.get_width() / 512.0
		var box: Rect2i = BELOW[called]
		var below := Rect2i(Vector2i(Vector2(box.position) * unit), Vector2i(Vector2(box.size) * unit))
		var print_: Image = _kanga().duplicate()
		print_.resize(int(150.0 * unit), int(150.0 * unit), Image.INTERPOLATE_LANCZOS)
		# The folds of the old cloth are kept: its light and shade, over the new colour.
		var light: PackedFloat32Array = [0.0, 0.0]
		var count: PackedInt32Array = [0, 0]
		for y: int in range(0, image.get_height(), 8):
			for x: int in range(0, image.get_width(), 8):
				var part: int = int(below.has_point(Vector2i(x, y)))
				light[part] += image.get_pixel(x, y).get_luminance()
				count[part] += 1
		# A corner of a sleeve lies in that part too: it is told apart by its colour, the blue of her
		# skirt from the yellow shirt, the tan of his trousers from the dark one.
		for y: int in image.get_height():
			for x: int in image.get_width():
				var was: Color = image.get_pixel(x, y)
				var low: bool = below.has_point(Vector2i(x, y)) and (was.b > was.r if printed else was.r > was.b * 1.15)
				if low and not printed:
					continue
				var shade: float = clampf(was.get_luminance() * count[int(low)] / maxf(light[int(low)], 0.01), 0.75, 1.15)
				var colour: Color = print_.get_pixel(x % print_.get_width(), y % print_.get_height()) if low else top
				image.set_pixel(x, y, Color(colour.r * shade, colour.g * shade, colour.b * shade))
		image.generate_mipmaps()
		_made[called] = ImageTexture.create_from_image(image)
	if clothes.material_override is ShaderMaterial:
		var cloth := clothes.material_override.duplicate() as ShaderMaterial
		cloth.set_shader_parameter(&"cloth", _made[called])
		clothes.material_override = cloth
	else:
		var look := clothes.material_override.duplicate() as StandardMaterial3D
		look.albedo_texture = _made[called]
		clothes.material_override = look


## The height over which the cloth lies: over the forehead, above the ears, low into the neck.
static func _rim(round_: float, eyes: float) -> float:
	return eyes + lerpf(0.048, -0.062, smoothstep(0.8, 2.5, absf(round_)))


## A piece of the skin of the head, `out_by` m further out and skinned as it is. kept: (round, y, rim)
## -> whether a point belongs to it; round is 0 in front. A cloth is drawn down to its rim and is wound
## thick on top and behind.
static func _shell(skeleton: Skeleton3D, called: String, eyes: AABB, look: Material, out_by: float, kept: Callable, cloth: bool = false) -> void:
	var skin := skeleton.get_node(^"Skin") as MeshInstance3D
	var high: float = eyes.get_center().y
	var middle: float = eyes.position.z + 0.085
	var mesh := ArrayMesh.new()
	for surface: int in skin.mesh.get_surface_count():
		var arrays: Array = skin.mesh.surface_get_arrays(surface)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var out: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var moved: PackedVector3Array = at.duplicate()
		var uv := PackedVector2Array()
		uv.resize(at.size())
		var in_it := PackedByteArray()
		in_it.resize(at.size())
		for n: int in at.size():
			var round_: float = atan2(at[n].x, -(at[n].z - middle))
			var rim: float = _rim(round_, high)
			in_it[n] = int(kept.call(round_, at[n].y, rim))
			var p: Vector3 = at[n]
			var full: float = 0.0
			if cloth:
				p.y = maxf(p.y, rim)
				full = smoothstep(high + 0.04, high + 0.12, p.y) * smoothstep(-0.06, 0.06, p.z - middle)
			moved[n] = p + out[n] * (out_by + 0.035 * full) + Vector3.UP * 0.012 * full
			uv[n] = Vector2(absf(round_) / PI * 2.0, p.y * 5.0)
		var taken := PackedInt32Array()
		for n: int in range(0, index.size(), 3):
			var count: int = in_it[index[n]] + in_it[index[n + 1]] + in_it[index[n + 2]]
			# Of the neck and below nothing: the arms are as high as the chin in the pose at rest.
			if count > 0 and at[index[n]].y > high - 0.09 and absf(at[index[n]].x) < 0.14:
				taken.append_array(index.slice(n, n + 3))
		if taken.is_empty():
			continue
		arrays[Mesh.ARRAY_VERTEX] = moved
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = taken
		arrays[Mesh.ARRAY_TANGENT] = null
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				skin.mesh.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		mesh.surface_set_material(mesh.get_surface_count() - 1, look)
	var shell := MeshInstance3D.new()
	shell.name = called
	shell.mesh = mesh
	shell.skin = skin.skin
	shell.skeleton = ^".."
	skeleton.add_child(shell)


## A cloth wound round the head.
static func _scarf(skeleton: Skeleton3D) -> void:
	var eyes: AABB = (skeleton.get_node(^"Eyes") as MeshInstance3D).get_aabb()
	var high: float = eyes.get_center().y
	var middle: float = eyes.position.z + 0.085
	var cloth := StandardMaterial3D.new()
	var print_: Image = _kanga().duplicate()
	print_.generate_mipmaps()
	cloth.albedo_texture = ImageTexture.create_from_image(print_)
	cloth.roughness = 0.9
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shell(skeleton, "Scarf", eyes, cloth, 0.016, func(_round: float, y: float, rim: float) -> bool: return y > rim, true)
	# The knot, high at the back, with its two ends.
	var back: float = middle + 0.085
	var head: Node3D = _on_head(skeleton)
	for one: Array in [[Vector3(0.0, high + 0.11, back), Vector3(0.11, 0.07, 0.07), 0.0],
			[Vector3(-0.05, high + 0.13, back + 0.02), Vector3(0.09, 0.035, 0.04), 0.7],
			[Vector3(0.05, high + 0.13, back + 0.02), Vector3(0.09, 0.035, 0.04), -0.7]]:
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		ball.material = cloth
		_hang(head, skeleton, ball, Transform3D(Basis(Vector3.BACK, one[2]).scaled_local(one[1]), one[0]))


## Lines of the face in the picture of the skin, which lies sideways there, forehead to the left:
## [from, to, how dark], in pixels of 2048. Over the brow, under the eyes, at their corners, nose to mouth.
const LINES: Array[Array] = [
	[Vector2(1598, 1000), Vector2(1594, 1126), 0.24], [Vector2(1626, 988), Vector2(1620, 1138), 0.30], [Vector2(1653, 1000), Vector2(1650, 1122), 0.22],
	[Vector2(1668, 1050), Vector2(1700, 1046), 0.25], [Vector2(1668, 1074), Vector2(1700, 1078), 0.25],
	[Vector2(1736, 962), Vector2(1744, 1010), 0.30], [Vector2(1744, 1110), Vector2(1736, 1158), 0.30],
	[Vector2(1712, 950), Vector2(1700, 918), 0.28], [Vector2(1722, 950), Vector2(1724, 914), 0.28], [Vector2(1712, 1170), Vector2(1700, 1202), 0.28], [Vector2(1722, 1170), Vector2(1724, 1206), 0.28],
	[Vector2(1790, 1022), Vector2(1868, 996), 0.40], [Vector2(1790, 1098), Vector2(1868, 1124), 0.40],
	[Vector2(1876, 1010), Vector2(1900, 1000), 0.30], [Vector2(1876, 1110), Vector2(1900, 1120), 0.30]]
const WIDE: float = 4.0 ## pixels of 2048 a line is soft to each side


## There is no older woman's face yet: the lines are drawn into a young one, with the relief of the
## elder's skin, which lies on the same head, and grey at the temples under the cloth.
static func _older(skeleton: Skeleton3D) -> void:
	var skin := skeleton.get_node(^"Skin") as MeshInstance3D
	var look := skin.material_override.duplicate() as StandardMaterial3D
	var image: Image = look.albedo_texture.get_image().duplicate()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGB8)
	var unit: float = image.get_width() / 2048.0
	for line: Array in LINES:
		var from: Vector2 = (line[0] as Vector2) * unit
		var to: Vector2 = (line[1] as Vector2) * unit
		var box: Rect2 = Rect2(from, Vector2.ZERO).expand(to).grow(WIDE * unit)
		for y: int in range(int(box.position.y), int(box.end.y) + 1):
			for x: int in range(int(box.position.x), int(box.end.x) + 1):
				var at := Vector2(x, y)
				var off: float = at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to)) / (WIDE * unit)
				if off < 1.0:
					# Fading out to the ends as well.
					var along: float = clampf((at - from).dot(to - from) / (to - from).length_squared(), 0.0, 1.0)
					var dark: float = float(line[2]) * (1.0 - off * off) * sin(PI * clampf(along, 0.08, 0.92))
					image.set_pixel(x, y, image.get_pixel(x, y).darkened(dark))
	image.generate_mipmaps()
	look.albedo_texture = ImageTexture.create_from_image(image)
	look.normal_enabled = true
	look.normal_texture = load(Person.DIR + "designed_elder_normal.jpg")
	look.normal_scale = 1.3
	skin.material_override = look
	var eyes: AABB = (skeleton.get_node(^"Eyes") as MeshInstance3D).get_aabb()
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.36, 0.35, 0.34)
	grey.roughness = 0.8
	_shell(skeleton, "Temples", eyes, grey, 0.002, func(round_: float, y: float, rim: float) -> bool:
		return absf(round_) > 1.05 and absf(round_) < 1.5 and y < rim and y > rim - 0.03)


## A woven hat with a wide brim.
static func _hat(skeleton: Skeleton3D) -> void:
	var eyes: AABB = (skeleton.get_node(^"Eyes") as MeshInstance3D).get_aabb()
	var high: float = eyes.get_center().y
	var middle: float = eyes.position.z + 0.085
	var straw := StandardMaterial3D.new()
	straw.albedo_color = Color(0.72, 0.56, 0.28)
	straw.roughness = 0.95
	var head: Node3D = _on_head(skeleton)
	# Pushed back a little, as one wears it who looks out over water.
	var worn := Transform3D(Basis.IDENTITY, Vector3(0.0, high + 0.05, middle)) * Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3.ZERO)
	for one: Array in [[-0.022, 0.19, 0.20, 0.012], [0.025, 0.098, 0.11, 0.09]]:
		var round_ := CylinderMesh.new()
		round_.top_radius = one[1]
		round_.bottom_radius = one[2]
		round_.height = one[3]
		round_.material = straw
		_hang(head, skeleton, round_, worn * Transform3D(Basis.IDENTITY, Vector3(0.0, one[0], 0.0)))


static func _on_head(skeleton: Skeleton3D) -> BoneAttachment3D:
	var head := BoneAttachment3D.new()
	head.bone_name = "Head"
	skeleton.add_child(head)
	return head


## at: in the space of the body at rest.
static func _hang(head: Node3D, skeleton: Skeleton3D, mesh: Mesh, at: Transform3D) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.transform = skeleton.get_bone_global_rest(skeleton.find_bone("Head")).affine_inverse() * at
	head.add_child(part)
