class_name Wound
extends Node
## Where a blade cut somebody: a dark cut and a stain that spreads through the cloth, drops on the
## ground behind whoever walks, a pool under whoever lies still. No more than that is shown. How much
## is lost is only counted here; what it does to somebody is up to others.
##
## Where it is on the body is worked out once, on a second thread, and painted into a small picture for
## the cloth and one for the skin. After that it costs next to nothing and moves with the body.

const SIZE: int = 256 ## of the pictures
const SPREADS: float = 13.0 ## s until the stain has its size
const FADES: float = 0.0075 ## per s: how fast a wound stops by itself
const LOSES: float = 0.0075 ## per s: of all there is, at `bleeds` 1
const LOOKS: float = 0.1 ## s between two looks at the ground
const FOREHEAD: float = 0.13 ## m over the joint of the head
const PRESSED: float = 0.12 ## what still comes out under a hand
const HIDDEN: Array[StringName] = [&"Eyes", &"Teeth", &"Lashes", &"Brows", &"Hair", &"Crop"]
## From one joint to the next, and how thick the body is round that, in m.
const LIMBS: Array[Array] = [["Head", "", 0.10], ["Neck", "Head", 0.06], ["Chest", "Neck", 0.14], ["Hips", "Chest", 0.14],
	["LeftUpperArm", "LeftLowerArm", 0.05], ["LeftLowerArm", "LeftHand", 0.04], ["LeftHand", "LeftMiddleProximal", 0.03], ["LeftUpperLeg", "LeftLowerLeg", 0.08], ["LeftLowerLeg", "LeftFoot", 0.05],
	["RightUpperArm", "RightLowerArm", 0.05], ["RightLowerArm", "RightHand", 0.04], ["RightHand", "RightMiddleProximal", 0.03], ["RightUpperLeg", "RightLowerLeg", 0.08], ["RightLowerLeg", "RightFoot", 0.05]]
const SHADER: String = "
shader_type spatial;
render_mode blend_mix, depth_draw_never;
uniform sampler2D where_cut : filter_linear, repeat_disable; // r: the new stain, g: the cuts, b: what was stained before
uniform sampler2D cloth : filter_linear, repeat_disable, hint_default_black; // r: how far from the middle of a cloth tied round, b: where there may be one
uniform float tied = 0.0;
uniform float seen = 1.0; // 0 where blood is switched off
uniform float spread = 0.0;
uniform float dry = 0.0;
" + SkirtCloth.STRETCH + "
void vertex() {
	VERTEX = stretched(VERTEX);
	if (tied > 0.0) {
		vec3 band = textureLod(cloth, UV, 0.0).rgb;
		VERTEX += NORMAL * 0.007 * step(0.5, band.b) * (1.0 - smoothstep(0.036, 0.05, abs(band.r - 0.5) * 0.2));
	}
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec3 here = texture(where_cut, UV).rgb;
	float uneven = (noise(UV * 38.0) * 0.6 + noise(UV * 110.0) * 0.4 - 0.5) * 0.7;
	float edge = 1.0 - spread * 0.85;
	float soaked = here.r + uneven * here.r;
	// Thin where it has only just come to.
	float stain = here.r > 0.01 ? smoothstep(edge, edge + 0.07, soaked) * mix(0.62, 1.0, smoothstep(edge, edge + 0.45, soaked)) : 0.0;
	stain = max(stain, here.b) * seen;
	float cut = smoothstep(0.45, 0.75, here.g + uneven * 0.3) * seen;
	ALBEDO = mix(mix(vec3(0.085, 0.003, 0.004), vec3(0.042, 0.005, 0.004), dry), vec3(0.028, 0.001, 0.001), cut);
	ROUGHNESS = mix(0.55, 0.9, dry);
	SPECULAR = 0.25;
	ALPHA = max(stain * 0.92, cut * 0.96);
	if (tied > 0.0) {
		vec3 band = texture(cloth, UV).rgb;
		float off = (band.r - 0.5) * 0.2 + (noise(UV * 60.0) - 0.5) * 0.007; // m, its edge is not straight
		float there = smoothstep(0.6, 0.9, band.b) * (1.0 - smoothstep(0.040, 0.044, abs(off)));
		// Three turns, one a little over the other, and what comes through them.
		float turn = fract(off / 0.028 + 0.5 + noise(UV * 22.0) * 0.35);
		vec3 cotton = vec3(0.56, 0.50, 0.40) * mix(0.55, 1.0, smoothstep(0.0, 0.22, turn)) * (0.86 + 0.14 * noise(UV * 420.0));
		float through = smoothstep(0.62, 0.95, here.r + uneven * 0.25) * 0.75 * seen;
		ALBEDO = mix(ALBEDO, mix(cotton, vec3(0.10, 0.008, 0.007), through), there);
		ROUGHNESS = mix(ROUGHNESS, 0.95, there);
		ALPHA = max(ALPHA, there);
	}
}"

static var shown: bool = true: ## whether any of it is to be seen
	set(value):
		shown = value
		for wound: Wound in _all:
			wound._show()
static var _all: Array[Wound] = []
static var _shader: Shader
static var _shapes: Dictionary = {} # Mesh -> [corners, their marks on the picture, normals, triangles]

var bleeds: float = 0.0 ## 0 to 1, how much just now
var lost: float = 0.0 ## 0 to 1, of all there is
var pressed: bool = false
var bound: bool = false
var cuts: int = 0
var limb: String = "" ## the bone of the last cut
var _person: Person
var _local := Vector3.ZERO # the last cut, seen from its bone
var _waiting: Array[Array] = [] # [cut, its way, how deep] at rest, not painted yet
var _painting: Array = []
var _task: int = -1
var _ties: bool = false # a cloth is being worked out, not a cut
var _pictures: Dictionary = {} # MeshInstance3D -> PackedByteArray
var _bands: Dictionary = {} # MeshInstance3D -> PackedByteArray, of the cloth
var _coats: Dictionary = {} # MeshInstance3D -> ShaderMaterial
var _spread: float = 0.0
var _age: float = 0.0
var _late: float = 0.0 # s since it was last looked after
var _stood := Vector3.INF
var _walked: float = 0.0
var _still: float = 0.0
var _pool: int = -1
var _up := Vector3.UP
var _since: float = 0.0


## Somebody is cut. at: the middle of the blade's edge, in the world, close to the skin or in it; way:
## where the blow goes; deep: 0 a scratch to 1.
static func cut(person: Person, at: Vector3, way: Vector3, deep: float) -> Wound:
	var wound: Wound = of(person)
	if wound == null:
		wound = Wound.new()
		wound.name = "Wound"
		wound._person = person
		person.add_child(wound)
	wound._add(at, way, clampf(deep, 0.0, 1.0))
	return wound


static func of(person: Person) -> Wound:
	return person.get_node_or_null(^"Wound") as Wound


## As if nothing had been.
static func clear(person: Person) -> void:
	var wound: Wound = of(person)
	if wound != null:
		person.remove_child(wound)
		wound.free()


## Reads the shapes of somebody's body, so that the first cut does not have to wait for that.
static func warm(person: Person) -> void:
	for part: MeshInstance3D in _parts(person):
		_shape(part.mesh)


## A hand on it, or no longer.
func press(on: bool = true) -> void:
	pressed = on


## Bound up by somebody who knows how.
func bind() -> void:
	bound = true
	bleeds = 0.0
	if limb != "":
		_waiting.append(_band())


## Covered with a dressing that others put on, without a cloth round the body.
func seal() -> void:
	bound = true
	bleeds = 0.0


## The cloth that is tied round it, at rest: its middle, the way of the limb, how far the skin may be
## from its axis, "cloth".
func _band() -> Array:
	var skeleton: Skeleton3D = _person._skeleton
	var row: Array = LIMBS.filter(func(one: Array) -> bool: return one[0] == limb)[0]
	var from: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone(limb)).origin
	if limb == "Head":
		return [from + Vector3(0.0, FOREHEAD, 0.0), Vector3.UP, 0.16, &"cloth"]
	var to: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone(row[1])).origin
	var way: Vector3 = to - from
	var cut_at: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone(limb)).orthonormalized() * _local
	var along: float = clampf((cut_at - from).dot(way) / way.length_squared(), 0.18, 0.8)
	return [from + way * along, way.normalized(), 0.21 if float(row[2]) > 0.1 else float(row[2]) + 0.06, &"cloth"]


## The last cut, in the world, for a hand to be laid on.
func place() -> Vector3:
	return _joint(limb) * _local


static func _parts(person: Person) -> Array[MeshInstance3D]:
	var parts: Array[MeshInstance3D] = []
	for part: MeshInstance3D in person._skeleton.find_children("*", "MeshInstance3D", true, false):
		if part.name not in HIDDEN and part.visible and part.mesh != null:
			parts.append(part)
	return parts


static func _shape(mesh: Mesh) -> Array:
	if not _shapes.has(mesh):
		var corners := PackedVector3Array()
		var marks := PackedVector2Array()
		var normals := PackedVector3Array()
		var triangles := PackedInt32Array()
		for surface: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_TEX_UV] == null or arrays[Mesh.ARRAY_INDEX] == null:
				continue
			var first: int = corners.size()
			corners.append_array(arrays[Mesh.ARRAY_VERTEX])
			marks.append_array(arrays[Mesh.ARRAY_TEX_UV])
			normals.append_array(arrays[Mesh.ARRAY_NORMAL])
			for index: int in arrays[Mesh.ARRAY_INDEX]:
				triangles.append(first + index)
		_shapes[mesh] = [corners, marks, normals, triangles]
	return _shapes[mesh]


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for part: MeshInstance3D in _coats:
		if is_instance_valid(part) and part.material_overlay == _coats[part]:
			part.material_overlay = (_coats[part] as ShaderMaterial).next_pass
	_coats.clear()


## Where a bone is, in the world.
func _joint(bone: String) -> Transform3D:
	return _person._skeleton.global_transform * _person._skeleton.get_bone_global_pose(_person._skeleton.find_bone(bone)).orthonormalized()


func _add(at: Vector3, way: Vector3, deep: float) -> void:
	var skeleton: Skeleton3D = _person._skeleton
	var least: float = INF
	for row: Array in LIMBS:
		if skeleton.find_bone(row[0]) < 0:
			continue
		var from: Vector3 = _joint(row[0]).origin
		var to: Vector3 = _joint(row[1]).origin if row[1] != "" else from + (from - _joint("Neck").origin)
		var away: float = Geometry3D.get_closest_point_to_segment(at, from, to).distance_to(at) - float(row[2])
		if away < least:
			least = away
			limb = row[0]
	var bone: Transform3D = _joint(limb)
	_local = bone.affine_inverse() * at
	var rest: Transform3D = skeleton.get_bone_global_rest(skeleton.find_bone(limb)).orthonormalized()
	_waiting.append([rest * _local, rest.basis * (bone.basis.inverse() * way.normalized()), deep * (0.15 if limb == "Head" else 1.0)]) # little on a face
	cuts += 1
	bound = false
	bleeds = minf(maxf(bleeds, 0.25 + 0.75 * deep) + (0.15 * deep if cuts > 1 else 0.0), 1.0)
	_still = 0.0
	if shown:
		var marks: BloodMarks = BloodMarks.near(_person)
		for n: int in 2 + int(deep * 4.0):
			marks.fall(at, _floor(at), _up, way * randf_range(0.2, 0.7) + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3)))


## The ground under a place: people of a town only know the height they stand at, and beside them the
## slope goes on. Its lean is kept in _up.
func _floor(at: Vector3) -> Vector3:
	_up = Vector3.UP
	if _person.is_inside_tree():
		var hit: Dictionary = _person.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at + Vector3.DOWN * 2.5, 1))
		if not hit.is_empty():
			_up = hit["normal"]
			return hit["position"]
	return Vector3(at.x, _person.ground.call(at) if _person.ground.is_valid() else _person.global_position.y, at.z)


func _process(delta: float) -> void:
	_age += delta
	if not bound:
		bleeds = maxf(bleeds - FADES * delta * (2.5 if pressed else 1.0), 0.0)
	var flows: float = bleeds * (PRESSED if pressed else 1.0)
	lost = minf(lost + flows * LOSES * delta, 1.0)
	_paint()
	if _spread < 1.0 and flows > 0.0 and _task < 0:
		_spread = minf(_spread + delta / SPREADS * (0.4 + flows), 1.0)
	_late += delta
	if _late < 0.1:
		return
	delta = _late
	_late = 0.0
	for part: MeshInstance3D in _coats:
		var coat: ShaderMaterial = _coats[part]
		coat.set_shader_parameter(&"spread", _spread)
		coat.set_shader_parameter(&"dry", clampf((_age - 40.0) / 120.0, 0.0, 1.0))
		if (shown or _bands.has(part)) and part.material_overlay != coat:
			_lay(part, coat)
	_since += delta
	if _since >= LOOKS:
		if shown and flows > 0.03:
			_drip(_since, flows)
		_since = 0.0


## Drops where somebody walks, a pool where they lie.
func _drip(delta: float, flows: float) -> void:
	var here: Vector3 = _person.global_position
	if _stood == Vector3.INF:
		_stood = here
	var moved: float = Vector2(here.x - _stood.x, here.z - _stood.z).length()
	_stood = here
	var at: Vector3 = place()
	var ground: Vector3 = _floor(at)
	if _joint("Hips").origin.y - _floor(_joint("Hips").origin).y < 0.42 and not _person.sitting and not _person.swimming:
		_still = _still + delta if moved < 0.4 * delta else 0.0
		if _still > 1.2:
			_pool = BloodMarks.near(_person).pool(_pool, ground, _up, delta * flows * 0.028)
		return
	_pool = -1
	_still = 0.0
	if _person.swimming or moved > 3.0:
		return
	_walked += moved + delta * 0.25
	if _walked > lerpf(2.6, 0.7, flows):
		_walked = randf_range(-0.3, 0.2)
		BloodMarks.near(_person).fall(at, ground, _up, Vector3.ZERO)


func _show() -> void:
	for part: MeshInstance3D in _coats:
		var coat: ShaderMaterial = _coats[part]
		coat.set_shader_parameter(&"seen", float(shown))
		if shown or _bands.has(part):
			_lay(part, coat)
		elif part.material_overlay == coat:
			part.material_overlay = coat.next_pass


## Over whatever lies there already, as the bites of Person.set_hurt.
static func _lay(part: MeshInstance3D, coat: ShaderMaterial) -> void:
	if part.material_overlay != coat:
		coat.next_pass = part.material_overlay
		part.material_overlay = coat


## Has the next cut worked out, and puts on what is ready.
func _paint() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if not _ties:
			_spread = 0.12 + 0.2 * bleeds # soaked through at once, then slower
			_age = 0.0
		for entry: Dictionary in _painting:
			if entry["hit"] and _ties:
				_tie_on(entry["part"], entry["picture"])
			elif entry["hit"]:
				_put_on(entry["part"], entry["picture"])
		_painting.clear()
		return
	if _waiting.is_empty():
		return
	var next: Array = _waiting.pop_front()
	_ties = next.size() == 4
	var jobs: Array[Dictionary] = []
	for part: MeshInstance3D in _parts(_person):
		var shape: Array = _shape(part.mesh)
		if not shape[3].is_empty():
			jobs.append({"part": part, "shape": shape, "picture": (_bands if _ties else _pictures).get(part, PackedByteArray()), "hit": false})
	_painting = jobs
	_task = WorkerThreadPool.add_task(_wrap.bind(jobs, next) if _ties else _work_out.bind(jobs, next, _spread), false, "A wound")


func _put_on(part: MeshInstance3D, picture: PackedByteArray) -> void:
	_pictures[part] = picture
	var image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, picture)
	if _coats.has(part):
		((_coats[part] as ShaderMaterial).get_shader_parameter(&"where_cut") as ImageTexture).update(image)
		return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var coat := ShaderMaterial.new()
	coat.shader = _shader
	coat.set_shader_parameter(&"where_cut", ImageTexture.create_from_image(image))
	coat.set_shader_parameter(&"spread", _spread)
	coat.set_shader_parameter(&"seen", float(shown))
	_coats[part] = coat
	if shown:
		_lay(part, coat)


func _tie_on(part: MeshInstance3D, picture: PackedByteArray) -> void:
	_bands[part] = picture
	if not _coats.has(part):
		var clean := PackedByteArray()
		clean.resize(SIZE * SIZE * 3)
		_put_on(part, clean)
	var coat: ShaderMaterial = _coats[part]
	coat.set_shader_parameter(&"cloth", ImageTexture.create_from_image(Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, picture)))
	coat.set_shader_parameter(&"tied", 1.0)


## On the second thread too: how far each place of the skin is from the middle of the cloth.
static func _wrap(jobs: Array[Dictionary], band: Array) -> void:
	var middle: Vector3 = band[0]
	var way: Vector3 = band[1]
	var most: float = band[2]
	for job: Dictionary in jobs:
		var corners: PackedVector3Array = job["shape"][0]
		var marks: PackedVector2Array = job["shape"][1]
		var triangles: PackedInt32Array = job["shape"][3]
		var picture := PackedByteArray()
		for n: int in range(0, triangles.size(), 3):
			var off: Vector3 = corners[triangles[n]] - middle
			if absf(off.dot(way)) > 0.09 or (off - way * off.dot(way)).length() > most:
				continue
			if picture.is_empty():
				picture.resize(SIZE * SIZE * 3)
				job["hit"] = true
			var p: Vector2 = marks[triangles[n]].posmod(1.0) * SIZE
			var q: Vector2 = marks[triangles[n + 1]].posmod(1.0) * SIZE
			var r: Vector2 = marks[triangles[n + 2]].posmod(1.0) * SIZE
			var area: float = (q - p).cross(r - p)
			if absf(area) < 0.0001 or absf(area) > SIZE * SIZE * 0.1:
				continue
			var heights := Vector3(off.dot(way), (corners[triangles[n + 1]] - middle).dot(way), (corners[triangles[n + 2]] - middle).dot(way))
			var slack: float = 1.6 / sqrt(absf(area))
			for y: int in range(maxi(int(minf(p.y, minf(q.y, r.y)) - 1.5), 0), mini(int(maxf(p.y, maxf(q.y, r.y)) + 1.5), SIZE - 1) + 1):
				for x: int in range(maxi(int(minf(p.x, minf(q.x, r.x)) - 1.5), 0), mini(int(maxf(p.x, maxf(q.x, r.x)) + 1.5), SIZE - 1) + 1):
					var here := Vector2(x + 0.5, y + 0.5)
					var u: float = (here - p).cross(r - p) / area
					var v: float = (q - p).cross(here - p) / area
					if u < -slack or v < -slack or u + v > 1.0 + slack:
						continue
					var high: float = heights.x + (heights.y - heights.x) * u + (heights.z - heights.x) * v
					var index: int = (y * SIZE + x) * 3
					picture[index] = int(clampf(0.5 + high / 0.2, 0.0, 1.0) * 255.0)
					picture[index + 2] = 255
		job["picture"] = picture


## On the second thread, which only counts: whoever goes away waits for it.
static func _work_out(jobs: Array[Dictionary], one: Array, spread: float) -> void:
	var at: Vector3 = one[0]
	var way: Vector3 = one[1]
	var deep: float = one[2]
	# The surface nearest to the blade.
	var least: float = INF
	var spot: Vector3 = at
	var out := Vector3.UP
	for job: Dictionary in jobs:
		var corners: PackedVector3Array = job["shape"][0]
		for n: int in corners.size():
			var away: float = corners[n].distance_squared_to(at)
			if away < least:
				least = away
				spot = corners[n]
				out = job["shape"][2][n]
	# The cut lies the way the blade went, along the skin.
	var along: Vector3 = way - out * way.dot(out)
	along = along.normalized() if along.length() > 0.2 else out.cross(Vector3.FORWARD if absf(out.z) < 0.8 else Vector3.RIGHT).normalized()
	var half: float = 0.022 + 0.045 * deep
	var reach: float = 0.06 + 0.10 * deep
	# It runs down: down the trunk and legs, and in an arm that is held out here, towards the hand.
	var down := Vector3(signf(spot.x), 0.0, 0.0) if absf(spot.x) > 0.22 and spot.y > 1.0 else Vector3.DOWN
	for job: Dictionary in jobs:
		_mark(job, spot, out, along, half, reach, down, spread)


static func _mark(job: Dictionary, spot: Vector3, out: Vector3, along: Vector3, half: float, reach: float, down: Vector3, spread: float) -> void:
	var corners: PackedVector3Array = job["shape"][0]
	var marks: PackedVector2Array = job["shape"][1]
	var triangles: PackedInt32Array = job["shape"][3]
	var picture: PackedByteArray = job["picture"]
	if not picture.is_empty():
		# What the earlier cuts have stained stays as it is, also where this one does not reach.
		job["hit"] = true
		var edge: float = 1.0 - spread * 0.85
		for n: int in range(0, picture.size(), 3):
			if picture[n] > 0:
				picture[n + 2] = maxi(picture[n + 2], int(smoothstep(edge, edge + 0.10, picture[n] / 255.0) * 255.0))
				picture[n] = 0
		job["picture"] = picture
	var near := PackedInt32Array()
	var far: float = (reach * 3.4) * (reach * 3.4)
	for n: int in range(0, triangles.size(), 3):
		if corners[triangles[n]].distance_squared_to(spot) < far:
			near.append(n)
	if near.is_empty():
		return
	if picture.is_empty():
		picture.resize(SIZE * SIZE * 3)
	var level: Vector3 = down.cross(out).normalized()
	for n: int in near:
		var a: Vector3 = corners[triangles[n]]
		var b: Vector3 = corners[triangles[n + 1]]
		var c: Vector3 = corners[triangles[n + 2]]
		var p: Vector2 = marks[triangles[n]].posmod(1.0) * SIZE
		var q: Vector2 = marks[triangles[n + 1]].posmod(1.0) * SIZE
		var r: Vector2 = marks[triangles[n + 2]].posmod(1.0) * SIZE
		var area: float = (q - p).cross(r - p)
		if absf(area) < 0.0001 or absf(area) > SIZE * SIZE * 0.1:
			continue
		# A little over the edge of each, so that no seam shows.
		for y: int in range(maxi(int(minf(p.y, minf(q.y, r.y)) - 1.0), 0), mini(int(maxf(p.y, maxf(q.y, r.y)) + 1.0), SIZE - 1) + 1):
			for x: int in range(maxi(int(minf(p.x, minf(q.x, r.x)) - 1.0), 0), mini(int(maxf(p.x, maxf(q.x, r.x)) + 1.0), SIZE - 1) + 1):
				var here := Vector2(x + 0.5, y + 0.5)
				var u: float = (here - p).cross(r - p) / area
				var v: float = (q - p).cross(here - p) / area
				var slack: float = 1.2 / sqrt(absf(area))
				if u < -slack or v < -slack or u + v > 1.0 + slack:
					continue
				var off: Vector3 = a + (b - a) * u + (c - a) * v - spot
				var run: float = clampf(off.dot(along), -half, half)
				var side: Vector3 = off - along * run
				var fall: float = side.dot(down)
				# In streaks, some of which run further than others.
				var across: float = off.dot(level)
				var runs: float = 0.5 + 0.3 * sin(across * 260.0 + spot.y * 90.0) + 0.2 * sin(across * 611.0 + spot.x * 70.0)
				var wide: float = (side - down * fall * (lerpf(0.05, 0.72, runs * runs) if fall > 0.0 else 0.0)).length()
				var index: int = (y * SIZE + x) * 3
				var stain: int = int(clampf(1.0 - wide / reach, 0.0, 1.0) * 255.0)
				if stain == 0:
					continue
				job["hit"] = true
				picture[index] = maxi(picture[index], stain)
				# Thin at its ends.
				var slit: float = 0.0045 + 0.004 * (1.0 - absf(run) / half)
				picture[index + 1] = maxi(picture[index + 1], int(clampf(1.0 - side.length() / (slit * 2.0), 0.0, 1.0) * 255.0))
	job["picture"] = picture
