extends SceneTree
## Makes hair that grows from the scalp of a figure: assets/people/hairdos/<figure>_<hairdo>.res, its curls
## and its pictures. Run it again after build_people.py:
##   godot --headless --path . --script assets/people/source/make_hair.gd
## The head looks to -z. All is in the space of the skeleton at rest and goes with the bone of the head.

const DIR: String = "res://assets/people/"
const LAYERS: int = 6 ## of loose curls round a solid middle
const LOOSE: float = 0.013 ## m they reach out of it
const CURL: float = 0.028 ## m that one repeat of the picture of the curls covers
const BRAID: float = 0.0042 ## m thick, half
const RING: float = 0.027 ## m between two rings of a braid
const APART: float = 0.0165 ## m between two braids on the scalp
const ROUND: float = 0.140 ## m from the middle of an afro to its edge
const PLAIN: int = 2200 ## triangles of the scalp at most, under an afro

var _noise := FastNoiseLite.new()
var _random := RandomNumberGenerator.new()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_noise.frequency = 26.0
	_noise.seed = 5
	_pictures()
	for called: String in Person.OUT:
		var hairdo: String = Person.worn(called).get("Hair", "")
		if Person.HAIRDOS.has(hairdo):
			_make(Person.figure(called), hairdo)
		var donor: String = Person.worn(called).get("ShoesOf", "")
		if donor != "":
			_shoes(Person.figure(called), donor)
	quit()


func _make(figure: String, hairdo: String) -> void:
	_random.seed = hash(figure + hairdo)
	var model := (load(DIR + figure + ".glb") as PackedScene).instantiate() as Node3D
	var parts: Dictionary = {}
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		parts[String(part.name)] = part
	var scalp: Dictionary = _scalp(parts["Skin"])
	var skin: Skin = (parts["Skin"] as MeshInstance3D).skin
	var bone: int = -1
	for n: int in skin.get_bind_count():
		if skin.get_bind_name(n) == &"Head":
			bone = n
	assert(bone >= 0)
	var solid := ArrayMesh.new()
	var curls: ArrayMesh = null
	match hairdo:
		"afro":
			var ball: Dictionary = _afro(scalp)
			_add(solid, ball, bone)
			curls = _curls(ball, scalp["middle"], bone)
		"puffs":
			var both: Dictionary = _puffs(scalp)
			_add(solid, both, bone)
			curls = _curls(both, Vector3.INF, bone)
		"box_braids":
			_add(solid, _braids(scalp, parts), bone)
	ResourceSaver.save(solid, "%shairdos/%s_%s.res" % [DIR, figure, hairdo], ResourceSaver.FLAG_COMPRESS)
	var count: int = (solid.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	if curls != null:
		ResourceSaver.save(curls, "%shairdos/%s_%s_curls.res" % [DIR, figure, hairdo], ResourceSaver.FLAG_COMPRESS)
		count += (curls.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	print("%s %s: %d triangles" % [figure, hairdo, count])
	model.free()


## The shoes of somebody else, moved to where this one's feet are.
func _shoes(figure: String, donor: String) -> void:
	var feet: Array = []
	var shoes: Array[MeshInstance3D] = []
	var models: Array[Node3D] = []
	for called: String in [donor, figure]:
		var model := (load(DIR + called + ".glb") as PackedScene).instantiate() as Node3D
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		feet.append([skeleton.get_bone_global_rest(skeleton.find_bone("LeftFoot")).origin, skeleton.get_bone_global_rest(skeleton.find_bone("RightFoot")).origin])
		shoes.append(skeleton.get_node(^"Shoes"))
		models.append(model)
	var arrays: Array = shoes[0].mesh.surface_get_arrays(0)
	var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var marks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for n: int in corners.size():
		var side: int = 0 if signf(corners[n].x) == signf((feet[0][0] as Vector3).x) else 1
		var by: Vector3 = feet[1][side] - feet[0][side]
		if marks[n].x > 0.83 and marks[n].y < 0.27:
			# The socks go round an ankle that may be thicker.
			var axis: Vector3 = feet[0][side]
			corners[n] += Vector3(corners[n].x - axis.x, 0.0, corners[n].z - axis.z).normalized() * 0.006
		corners[n] += Vector3(by.x, 0.0, by.z)
	arrays[Mesh.ARRAY_VERTEX] = corners
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	for n: int in bones.size():
		var named: StringName = shoes[0].skin.get_bind_name(bones[n])
		for k: int in shoes[1].skin.get_bind_count():
			if shoes[1].skin.get_bind_name(k) == named:
				bones[n] = k
				break
	arrays[Mesh.ARRAY_BONES] = bones
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ResourceSaver.save(mesh, "%shairdos/%s_shoes_of_%s.res" % [DIR, figure, donor], ResourceSaver.FLAG_COMPRESS)
	print("%s in the shoes of %s, feet %.3f and %.3f m high" % [figure, donor, feet[1][0].y, feet[0][0].y])
	for model: Node3D in models:
		model.free()


## The part of the skin where the picture has hair, as crop() of build_people.py finds it.
func _scalp(part: MeshInstance3D) -> Dictionary:
	var arrays: Array = part.mesh.surface_get_arrays(0)
	var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var marks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var picture := Image.load_from_file(ProjectSettings.globalize_path(DIR + "designed_umber.jpg"))
	picture.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	picture.resize(512, 512, Image.INTERPOLATE_BILINEAR)
	var thick := PackedFloat32Array()
	thick.resize(corners.size())
	var chin: float = -INF # nothing that shares the picture lower down
	for corner: Vector3 in corners:
		chin = maxf(chin, corner.y)
	chin -= 0.24
	for n: int in corners.size():
		if corners[n].y < chin:
			continue
		var u: float = marks[n].x
		var t: float = marks[n].y
		if u < 0.62 or t < 0.17 or t > 0.86 or u > 0.90:
			continue
		var colour: Color = picture.get_pixel(clampi(int(u * 511.0), 0, 511), clampi(int(t * 511.0), 0, 511))
		var hair: float = 1.0 if u < 0.735 else clampf((0.27 - (colour.r * 0.3 + colour.g * 0.5 + colour.b * 0.2)) / 0.10, 0.0, 1.0)
		hair *= 1.0 - clampf((u - 0.77) / 0.02, 0.0, 1.0) * clampf(1.0 - (absf(t - 0.51) - 0.10) / 0.05, 0.0, 1.0)
		thick[n] = hair
	var kept := PackedInt32Array()
	var used: Dictionary = {}
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for n: int in range(0, indices.size(), 3):
		if minf(minf(thick[indices[n]], thick[indices[n + 1]]), thick[indices[n + 2]]) > 0.3:
			for k: int in 3:
				kept.append(indices[n + k])
				used[indices[n + k]] = true
	# The edge: whoever is in a triangle that is not kept, too; by place, as the corners at a seam are double.
	var edge: PackedVector3Array = []
	var bare: Dictionary = {}
	for n: int in range(0, indices.size(), 3):
		if not (used.has(indices[n]) and used.has(indices[n + 1]) and used.has(indices[n + 2])):
			for k: int in 3:
				bare[corners[indices[n + k]].snapped(Vector3.ONE * 0.0002)] = true
	var middle := Vector3.ZERO
	var points: PackedVector3Array = []
	for n: int in used:
		points.append(corners[n])
		middle += corners[n]
		if bare.has(corners[n].snapped(Vector3.ONE * 0.0002)):
			edge.append(corners[n])
	middle /= used.size()
	middle.y -= 0.035
	middle.x = 0.0
	return {"corners": corners, "indices": kept, "normals": arrays[Mesh.ARRAY_NORMAL], "points": points, "edge": edge, "middle": middle}


func _far_from(at: Vector3, points: PackedVector3Array) -> float:
	var least: float = INF
	for point: Vector3 in points:
		least = minf(least, at.distance_squared_to(point))
	return sqrt(least)


## A round afro: the scalp itself, moved out from the middle of the head, rounded towards the hairline.
func _afro(scalp: Dictionary) -> Dictionary:
	var number: Dictionary = {}
	var made: Dictionary = {"corners": PackedVector3Array(), "indices": PackedInt32Array(), "marks": PackedVector2Array(), "loose": PackedFloat32Array()}
	var middle: Vector3 = scalp["middle"]
	var centre: Vector3 = middle + Vector3(0.0, 0.052, 0.012)
	for index: int in _fewer(scalp):
		var from: Vector3 = scalp["corners"][index]
		var key: Vector3 = from.snapped(Vector3.ONE * 0.0002)
		if not number.has(key):
			number[key] = number.size()
			var out: Vector3 = (from - middle).normalized()
			var inside: float = clampf(_far_from(from, scalp["edge"]) / 0.042, 0.0, 1.0)
			var round_: float = sqrt(1.0 - pow(1.0 - inside, 2.0))
			var ball: Vector3 = centre + (from + out * 0.03 - centre).normalized() * (ROUND + 0.006 * _noise.get_noise_3dv(from))
			made["corners"].append((from + out * 0.004).lerp(ball, round_))
			made["marks"].append(Vector2.ZERO)
			made["loose"].append(0.35 + 0.65 * round_)
		made["indices"].append(number[key])
	return made


func _fewer(scalp: Dictionary) -> PackedInt32Array:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = scalp["corners"]
	arrays[Mesh.ARRAY_NORMAL] = scalp["normals"]
	arrays[Mesh.ARRAY_INDEX] = scalp["indices"]
	var made := ImporterMesh.new()
	made.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	made.generate_lods(60.0, 25.0, [])
	var chosen: PackedInt32Array = scalp["indices"]
	for level: int in made.get_surface_lod_count(0):
		if chosen.size() / 3 > PLAIN:
			chosen = made.get_surface_lod_indices(0, level)
	return chosen


## Two balls high on the back of the head; the rest of the hair lies close to the scalp.
func _puffs(scalp: Dictionary) -> Dictionary:
	var made: Dictionary = {"corners": PackedVector3Array(), "indices": PackedInt32Array(), "marks": PackedVector2Array(), "loose": PackedFloat32Array(), "from": PackedVector3Array()}
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 28
	ball.rings = 16
	var arrays: Array = ball.get_mesh_arrays()
	var middle: Vector3 = scalp["middle"]
	for side: float in [-1.0, 1.0]:
		var way: Vector3 = Vector3(side * 0.62, 1.0, 0.22).normalized()
		var root: Vector3 = middle + way * _reach(scalp, way)
		var at: Vector3 = root + way * 0.036
		var first: int = made["corners"].size()
		for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			# Drawn in where it is tied.
			var near: float = clampf(-point.dot(way), 0.0, 1.0)
			var wide: float = 0.052 * (1.0 - 0.30 * near * near) * (1.0 + 0.10 * _noise.get_noise_3dv(at + point * 0.052))
			made["corners"].append(at + point * wide)
			made["marks"].append(Vector2.ZERO)
			made["loose"].append(1.0 - 0.6 * near)
			made["from"].append(at)
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			made["indices"].append(first + index)
	return made


## How far the scalp is from the middle of the head that way.
func _reach(scalp: Dictionary, way: Vector3) -> float:
	var best: float = -1.0
	var far: float = 0.0
	for point: Vector3 in scalp["points"]:
		var off: Vector3 = point - (scalp["middle"] as Vector3)
		var close: float = off.normalized().dot(way)
		if close > best:
			best = close
			far = off.length()
	return far


## Layers of single curls round something solid, each further out and with fewer left in it.
func _curls(ball: Dictionary, middle: Vector3, bone: int) -> ArrayMesh:
	var made: Dictionary = {"corners": PackedVector3Array(), "indices": PackedInt32Array(), "marks": PackedVector2Array(), "colours": PackedColorArray(), "normals": PackedVector3Array()}
	var corners: PackedVector3Array = ball["corners"]
	var normals: PackedVector3Array = _normals(corners, ball["indices"])
	for layer: int in LAYERS:
		var t: float = (layer + 0.5) / LAYERS
		var needs: float = 0.42 + 0.5 * t
		var shade: float = 0.55 + 0.6 * t
		# Each triangle for itself, with the picture laid on from the side it looks to.
		for n: int in range(0, ball["indices"].size(), 3):
			var sum := Vector3.ZERO
			for k: int in 3:
				sum += normals[ball["indices"][n + k]]
			var side: int = sum.abs().max_axis_index()
			for k: int in 3:
				var index: int = ball["indices"][n + k]
				var at: Vector3 = corners[index] + normals[index] * LOOSE * t * float(ball["loose"][index])
				made["indices"].append(made["corners"].size())
				made["corners"].append(at)
				made["normals"].append(normals[index])
				var flat: Vector2 = [Vector2(at.z, at.y), Vector2(at.x, at.z), Vector2(at.x, at.y)][side]
				made["marks"].append(flat / CURL / 6.0) # the look repeats it 6 times
				made["colours"].append(Color(shade, shade, shade, 0.5 / needs))
	var mesh := ArrayMesh.new()
	_add(mesh, made, bone)
	return mesh


## Many thin braids, which lie back over the head and hang behind the ears and shoulders.
func _braids(scalp: Dictionary, parts: Dictionary) -> Dictionary:
	var made: Dictionary = {"corners": PackedVector3Array(), "indices": PackedInt32Array(), "marks": PackedVector2Array(), "normals": PackedVector3Array()}
	var middle: Vector3 = scalp["middle"]
	var roots: PackedVector3Array = []
	var points: Array = Array(scalp["points"] as PackedVector3Array)
	# From the hairline inwards, so that it is closed.
	points.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)
	for point: Vector3 in points:
		if _far_from(point, roots) > APART:
			roots.append(point)
	var back: Dictionary = {} # Vector2i of 2 cm -> how far back the clothes and the neck are
	for called: String in ["Skin", "Clothes", "Skirt"]:
		if parts.has(called):
			for point: Vector3 in (parts[called] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				for x: int in [-1, 0, 1]:
					for y: int in [-1, 0, 1]:
						var key := Vector2i(floori(point.x / 0.02) + x, floori(point.y / 0.02) + y)
						if absf(point.x) < 0.16 and point.y < middle.y - 0.08:
							back[key] = maxf(back.get(key, -INF), point.z)
	var chin: float = middle.y - 0.05
	for root: Vector3 in roots:
		var clear: float = _random.randf_range(0.003, 0.013)
		var end: float = middle.y - 0.36 + _random.randf_range(-0.05, 0.05)
		var line: PackedVector3Array = [root - (root - middle).normalized() * 0.002]
		var at: Vector3 = root
		var side: float = signf(root.x) if absf(root.x) > 0.004 else (-1.0 if _random.randf() < 0.5 else 1.0)
		while at.y > end and line.size() < 60:
			var off: Vector3 = at - middle
			var front: float = clampf((0.045 - off.z) / 0.08, 0.0, 1.0) # still before the ears
			var way: Vector3 = Vector3(side * 0.35 * front, -1.0 + front * 0.55, front * 1.1)
			var top: float = clampf(off.normalized().y, 0.0, 1.0)
			way += Vector3(side * 0.25, 0.0, 0.9) * top
			at += way.normalized() * RING
			off = at - middle
			if at.y > middle.y - 0.11:
				var least: float = _reach(scalp, off.normalized()) + BRAID * 0.6 + clear * clampf(line.size() / 5.0, 0.0, 1.0)
				if at.y > middle.y - 0.06 and (off.length() < least or line.size() < 4):
					at = middle + off.normalized() * least
			if at.y < chin:
				var key := Vector2i(floori(at.x / 0.02), floori(at.y / 0.02))
				var least: float = maxf(float(back.get(key, -INF)) + BRAID + clear * 1.3, middle.z + 0.045)
				at.z = maxf(at.z, lerpf(at.z, least, 0.7) if at.z < least - 0.03 else least)
				at.x = move_toward(at.x, clampf(at.x, -0.115, 0.115), 0.006)
			line.append(at)
		var most: float = 0.0
		for point: Vector3 in line:
			most = maxf(most, (point - middle).length())
		if most > 0.6:
			print("  a braid goes %.2f m off, from %s" % [most, root])
		_tube(made, line, _random.randf())
	return made


func _tube(made: Dictionary, line: PackedVector3Array, start: float) -> void:
	# Twice evened out.
	for turn: int in 2:
		var before: PackedVector3Array = line.duplicate()
		for n: int in range(2, line.size() - 1):
			line[n] = (before[n - 1] + before[n] * 2.0 + before[n + 1]) * 0.25
	const SIDES: int = 4
	var first: int = made["corners"].size()
	var across := Vector3.RIGHT
	for n: int in line.size():
		var along: Vector3 = (line[mini(n + 1, line.size() - 1)] - line[maxi(n - 1, 0)]).normalized()
		across = (across - along * across.dot(along)).normalized()
		var other: Vector3 = along.cross(across)
		var thick: float = BRAID * (1.0 if n < line.size() - 3 else [0.9, 0.7, 0.35][n - line.size() + 3])
		for k: int in SIDES + 1:
			var out: Vector3 = across.rotated(along, TAU * k / SIDES)
			made["corners"].append(line[n] + out * thick)
			made["normals"].append(out)
			made["marks"].append(Vector2(2.0 * k / SIDES, start + n * RING / 0.016))
		if n > 0:
			for k: int in SIDES:
				var a: int = first + (n - 1) * (SIDES + 1) + k
				var b: int = a + SIDES + 1
				for index: int in [a, b, a + 1, a + 1, b, b + 1]:
					made["indices"].append(index)
		assert(other.is_finite())


func _normals(corners: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var sums: Dictionary = {}
	for n: int in range(0, indices.size(), 3):
		var a: Vector3 = corners[indices[n]]
		var face: Vector3 = (corners[indices[n + 2]] - a).cross(corners[indices[n + 1]] - a)
		for k: int in 3:
			var key: Vector3 = corners[indices[n + k]].snapped(Vector3.ONE * 0.0002)
			sums[key] = sums.get(key, Vector3.ZERO) + face
	var made := PackedVector3Array()
	for corner: Vector3 in corners:
		made.append((sums.get(corner.snapped(Vector3.ONE * 0.0002), Vector3.UP) as Vector3).normalized())
	return made


func _add(mesh: ArrayMesh, made: Dictionary, bone: int) -> void:
	var corners: PackedVector3Array = made["corners"]
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_NORMAL] = made["normals"] if made.has("normals") else _normals(corners, made["indices"])
	var marks: PackedVector2Array = made["marks"]
	if made.has("loose"):
		for n: int in corners.size(): # something solid: round it like a map
			var off: Vector3 = arrays[Mesh.ARRAY_NORMAL][n]
			marks[n] = Vector2(atan2(off.x, off.z) / TAU * 12.0, off.y * 5.0)
	arrays[Mesh.ARRAY_TEX_UV] = marks
	arrays[Mesh.ARRAY_INDEX] = made["indices"]
	if made.has("colours"):
		arrays[Mesh.ARRAY_COLOR] = made["colours"]
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for n: int in corners.size():
		bones.append_array([bone, 0, 0, 0])
		weights.append_array([1.0, 0.0, 0.0, 0.0])
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	tool.commit(mesh)


## A plait seen from the side, one repeat of it, and dense curls; both with their relief.
func _pictures() -> void:
	const SIZE: int = 256
	var plait := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var high := Image.create(SIZE, SIZE, false, Image.FORMAT_RF)
	for y: int in SIZE:
		for x: int in SIZE:
			# Two rows of strands that lean towards each other.
			var u: float = float(x) / SIZE
			var v: float = float(y) / SIZE
			var half: float = fposmod(u * 2.0, 1.0)
			var lean: float = half if u < 0.5 else 1.0 - half
			var at: float = fposmod(v * 2.0 + lean * 0.9 + (0.5 if u < 0.5 else 0.0), 1.0)
			var bulge: float = sin(PI * at) * (0.55 + 0.45 * sin(PI * half))
			var strand: float = 0.5 + 0.5 * sin((at * 9.0 + half * 1.5) * TAU)
			var light: float = 0.006 + 0.026 * pow(bulge, 1.4) + 0.006 * strand * bulge
			plait.set_pixel(x, y, Color(light * 1.06, light, light * 0.96).linear_to_srgb())
			high.set_pixel(x, y, Color(bulge + strand * 0.08, 0.0, 0.0))
	plait.save_jpg(ProjectSettings.globalize_path(DIR + "box_braids.jpg"), 0.92)
	_relief(high, 5.0).save_jpg(ProjectSettings.globalize_path(DIR + "box_braids_normal.jpg"), 0.92)
	var curls := Image.load_from_file(ProjectSettings.globalize_path(DIR + "curls.png"))
	curls.convert(Image.FORMAT_RGBA8)
	curls.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	var dense := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	high = Image.create(SIZE, SIZE, false, Image.FORMAT_RF)
	for y: int in SIZE:
		for x: int in SIZE:
			var one: Color = curls.get_pixel(x, y)
			var light: float = 0.006 + 0.022 * one.a
			dense.set_pixel(x, y, Color(light * 1.08, light, light * 0.95).linear_to_srgb())
			high.set_pixel(x, y, Color(one.a, 0.0, 0.0))
	dense.save_jpg(ProjectSettings.globalize_path(DIR + "dense_curls.jpg"), 0.92)
	_relief(high, 3.0).save_jpg(ProjectSettings.globalize_path(DIR + "dense_curls_normal.jpg"), 0.92)


func _relief(high: Image, much: float) -> Image:
	var size: int = high.get_width()
	var made := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y: int in size:
		for x: int in size:
			var aside: float = high.get_pixel((x + 1) % size, y).r - high.get_pixel((x + size - 1) % size, y).r
			var down: float = high.get_pixel(x, (y + 1) % size).r - high.get_pixel(x, (y + size - 1) % size).r
			var out: Vector3 = Vector3(-aside * much, down * much, 1.0).normalized() * 0.5 + Vector3.ONE * 0.5
			made.set_pixel(x, y, Color(out.x, out.y, out.z))
	return made
