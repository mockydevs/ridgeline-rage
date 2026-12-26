class_name BeachClub
extends Club
## Ziwa Moto, "lake on fire": an open-air club on the shore of Kisumu, an invented place. It stands in the
## town itself: one rides up to it, walks down the steps and is there. Its music carries over the water.
## The origin is where the steps meet the terrace; -z looks over the lake, +z goes up to the car park.

const CALLED: String = "Ziwa Moto"
const STANDS := Vector3(-772.30, 3.2, 565.49)
const INLAND := Vector3(0.949, 0.0, 0.316)
const WIDE: float = 40.0 ## m along the shore
const DEEP: float = 24.0 ## m from the steps to the lake
const RISE: float = 2.55 ## m from the terrace up to the car park
const STAIRS: int = 17
const DANCE: Rect2 = Rect2(-5.0, -15.5, 10.0, 8.0) ## the dance floor, x and z
const ROUND_BAR := Vector3(13.0, 0.0, -7.6)
const POOL: Rect2 = Rect2(-18.0, -17.5, 9.0, 6.0)
const PARTY: Array[String] = ["woman6_c", "man_c", "woman2_c", "woman4", "man4_c", "woman7_c", "man2_c", "woman4_c", "woman_c", "man6_c",
	"woman5_c", "man3_c", "woman3_c", "man7_c", "woman3_b", "man4", "woman6_b", "woman2_b", "man4_b", "woman7", "man2",
	"woman_b", "man6_b"] ## as many as no group has twins
## Rings of friends who dance: where, and how many. They leave the middle free, for the player's dance.
const RINGS: Array[Vector3] = [Vector3(-1.4, -12.1, 5), Vector3(2.7, -12.2, 6), Vector3(0.6, -13.7, 4), Vector3(-1.0, -9.8, 5), Vector3(2.0, -9.5, 4)]
const DANCERS: int = 24 ## in all the rings
const TABLES: Array[Vector2] = [Vector2(-5.5, -13.4), Vector2(5.55, -14.0), Vector2(-5.5, -8.5)] ## high ones, by the floor
## x, z of the guests who do not dance, and which way they look (degrees; 0 to the lake).
const PLACES: Array[Vector3] = [
	Vector3(-4.8, -13.3, 80), Vector3(-5.65, -12.65, -40), Vector3(-5.45, -14.15, -140),
	Vector3(4.85, -14.1, -100), Vector3(5.7, -13.25, 35), Vector3(5.5, -14.75, 150),
	Vector3(-4.8, -8.5, 70), Vector3(-5.55, -7.75, -30), Vector3(-5.35, -9.25, -120),
	Vector3(-17.1, -2.05, 0), Vector3(-16.25, -2.05, 0), Vector3(-11.3, -2.05, 0), Vector3(-10.45, -2.05, 0), Vector3(12.2, -19.75, 180), Vector3(17.1, -19.75, 180),
	Vector3(17.95, -19.75, 180), Vector3(12.75, -17.6, 90), Vector3(10.63, -9.97, -135), Vector3(10.63, -5.23, -45), Vector3(13, -4.25, 0)]
const SITS: int = 11 ## the last ones
const STOOLS: int = 3 ## of these, the last ones, on the stools of the bar
const HEARD: float = 130.0 ## m
const SHADES: float = 45.0 ## m to which small things have shadows
const DANCES: float = 80.0 ## m to which they move; further off they keep still
const SEEN: float = 150.0 ## m to which the guests are there
const RESTS: float = 0.25 ## s between two looks at who is in the picture, while the view holds still

const DECKING: String = "
shader_type spatial;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
varying vec3 place;
void vertex() { place = VERTEX; }
void fragment() {
	vec2 at = vec2(place.x / 0.145, place.z / 2.6);
	float row = floor(at.x);
	at.y += hash(vec2(row, 3.0));
	vec2 inside = fract(at);
	float tone = hash(vec2(row, floor(at.y)));
	float close = clamp(1.0 - fwidth(at.x) * 1.5, 0.0, 1.0);
	float grain = mix(0.5, hash(floor(vec2(place.x * 330.0, place.z * 7.0 + tone * 40.0))), close);
	float gap = mix(0.9, smoothstep(0.0, 0.05, min(inside.x, 1.0 - inside.x)) * smoothstep(0.0, 0.003, min(inside.y, 1.0 - inside.y)), close);
	ALBEDO = mix(vec3(0.17, 0.095, 0.05), vec3(0.31, 0.19, 0.105), tone * 0.7 + grain * 0.3) * mix(0.2, 1.0, gap);
	ROUGHNESS = 0.55 + 0.15 * grain;
}"
const STONE: String = "
shader_type spatial;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
varying vec3 place;
varying vec3 facing;
void vertex() { place = VERTEX; facing = NORMAL; }
void fragment() {
	vec2 at = abs(facing.y) > 0.6 ? place.xz * vec2(1.0, 1.0) : vec2(abs(facing.x) > 0.6 ? place.z : place.x, place.y * 2.4);
	at *= 1.5;
	float row = floor(at.y);
	at.x += hash(vec2(row, 1.0));
	vec2 inside = fract(at);
	float tone = hash(vec2(floor(at.x), row));
	float close = clamp(1.0 - fwidth(at.y) * 1.5, 0.0, 1.0);
	float joint = mix(0.92, smoothstep(0.0, 0.05, min(min(inside.x, 1.0 - inside.x), min(inside.y, 1.0 - inside.y))), close);
	ALBEDO = mix(vec3(0.30, 0.25, 0.20), vec3(0.50, 0.44, 0.36), tone) * mix(0.45, 1.0, joint);
	ROUGHNESS = 0.9;
}"
const WATER: String = "
shader_type spatial;
varying vec3 place;
void vertex() { place = VERTEX; }
void fragment() {
	vec2 at = place.xz * 2.2;
	float a = sin(at.x * 1.7 + TIME * 1.1 + sin(at.y * 1.3 + TIME * 0.7)) + sin(at.y * 2.1 - TIME * 0.9 + sin(at.x * 1.1 - TIME * 0.5));
	float web = pow(1.0 - abs(a) * 0.5, 6.0);
	ALBEDO = vec3(0.02, 0.30, 0.36);
	EMISSION = vec3(0.01, 0.30, 0.38) * (0.35 + 0.9 * web);
	NORMAL_MAP = vec3(0.5 + 0.06 * cos(at.x * 3.0 + TIME * 1.7), 0.5 + 0.06 * cos(at.y * 3.4 - TIME * 1.3), 1.0);
	ROUGHNESS = 0.05;
	SPECULAR = 0.6;
}"
const FLAME: String = "
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
void vertex() {
	float high = 1.0 - UV.y;
	VERTEX.x += sin(TIME * 9.0 + VERTEX.y * 7.0 + NODE_POSITION_WORLD.x) * 0.07 * high;
	VERTEX.z += cos(TIME * 7.3 + VERTEX.y * 6.0 + NODE_POSITION_WORLD.z) * 0.07 * high;
}
void fragment() {
	float high = 1.0 - UV.y;
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = mix(vec3(1.0, 0.62, 0.16), vec3(1.0, 0.16, 0.02), high) * pow(face, 1.5) * (1.0 - high) * 1.5;
}"

var _tools: Dictionary = {} ## material -> SurfaceTool
var _lamps: Array[Light3D] = [] ## that burn after dark only
var _songs: bool
var _far: float = 0.0
var _small_shades: bool = true
var _small: Array[MeshInstance3D] = [] # what has no shadow from far off
var _look: float = 0.0
var _rests: float = 0.0 # s until the guests are looked over again
var _rested_from := Transform3D() # the view they were last looked over from


static func at() -> Transform3D:
	return Transform3D(Basis.looking_at(-INLAND), STANDS)


## Whether somebody at this place is a guest: on the terrace, or on the steps down to it.
func holds(where: Vector3) -> bool:
	var here: Vector3 = global_transform.affine_inverse() * where
	return absf(here.x) < WIDE * 0.5 + 0.3 and here.z > -DEEP - 0.3 and here.z < 2.0 and here.y > -0.6 and here.y < 3.0


func title() -> String:
	return CALLED


static func guests() -> int:
	return DANCERS + PLACES.size()


func dancing() -> int:
	return DANCERS


func middle() -> Vector3:
	return global_transform * Vector3(0.6, 0.0, -11.2)


func at_door(_here: Vector3) -> bool:
	return false


func at_bar(here: Vector3) -> bool:
	return absf(_flat_from(here, ROUND_BAR) - 3.5) < 0.9


## Where one can sit down and let the day go by.
func at_rest(here: Vector3) -> bool:
	return _flat_from(here, Vector3(-13.8, 0.0, -2.8)) < 1.6 or _flat_from(here, Vector3(14.6, 0.0, -18.4)) < 2.6


static func _flat_from(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func setup(known: Dictionary, songs: bool, ground_at: Callable = Callable()) -> void:
	_songs = songs
	for n: int in 2:
		_strips.append(_glow(LAMPS[n], 2.0))
	_build_terrace()
	_build_steps()
	_build_pool()
	_build_round_bar()
	_build_floor()
	_build_tables()
	_build_lounges()
	_build_palms(ground_at)
	for material: Material in _tools:
		var shown := MeshInstance3D.new()
		(_tools[material] as SurfaceTool).generate_tangents()
		shown.mesh = (_tools[material] as SurfaceTool).commit()
		shown.material_override = material
		add_child(shown)
	_tools.clear()
	_invite(known)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -60.0
	add_child(_music)
	_start_song(songs)
	light_up()


func _invite(known: Dictionary) -> void:
	folk = Townsfolk.new()
	folk.looks = PARTY
	add_child(folk)
	var spots: PackedVector3Array = []
	var places: Array[Vector4] = in_rings(RINGS)
	for place: Vector4 in places:
		spots.append(global_transform * Vector3(place.x, 0.0, place.y))
	for spot: Vector3 in PLACES:
		spots.append(global_transform * Vector3(spot.x, 0.0, spot.y))
	folk.setup(&"ziwa_moto", spots, middle(), known)
	for n: int in DANCERS:
		folk.people[n].global_rotation.y = global_rotation.y + places[n].z
		_join(Dancer.of(folk.people[n], beat, n), n, int(places[n].w))
	_hats()
	for n: int in range(DANCERS, guests()):
		folk.people[n].global_rotation.y = global_rotation.y + deg_to_rad(PLACES[n - DANCERS].z)
		folk.people[n].motion.pastime.cramped = true
	for n: int in range(guests() - SITS, guests()):
		folk.people[n].seat = 0.46 if n < guests() - STOOLS else 0.76
		folk.people[n].sitting = true
		folk.people[n].motion.pastime.allowed = false
	var dj := Person.new()
	folk.add_child(dj)
	dj.setup_as("woman4")
	dj.global_transform = global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.6, -21.6))
	var plays: Dancer = Dancer.of(dj, beat, 1)
	plays.energy = 0.7
	plays.on = true
	dancers.append(plays)
	var keeper := Person.new()
	folk.add_child(keeper)
	keeper.setup_as("man")
	keeper.global_transform = global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), ROUND_BAR + Vector3(-1.7, 0.0, 0.0))


## Lamps for the evening; call when the time of day has changed.
func light_up() -> void:
	for lamp: Light3D in _lamps:
		lamp.visible = TimeOfDay.is_dark()


func _process(delta: float) -> void:
	_keep_time(delta)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_far = _flat_from(camera.global_position, middle())
	_look -= delta
	if _look <= 0.0:
		_look = 0.4
		var there: bool = _far < SEEN
		if folk.visible != there:
			folk.visible = there
			folk.process_mode = Node.PROCESS_MODE_INHERIT if there else Node.PROCESS_MODE_DISABLED
		_shade_small(_far < SHADES)
		if _songs and _music.stream_paused != (_far > HEARD):
			_music.stream_paused = _far > HEARD
	_music.volume_db = lerpf(-9.0, -44.0, pow(clampf((_far - 8.0) / HEARD, 0.0, 1.0), 0.6))
	if _far > SEEN:
		return
	_rests -= delta
	var turned: bool = camera != null and _turned(camera.global_transform)
	if camera != null and (_rests <= 0.0 or turned):
		# Once more in the next frame: the edges of the picture may still be those from before the turn.
		_rests = 0.0 if turned else RESTS
		_rested_from = camera.global_transform
		_rest_unseen(camera)
	var hit: float = exp(-fposmod(_beats, 1.0) * 3.0)
	_tiles.set_shader_parameter("beat", _beats)
	for n: int in _strips.size():
		_strips[n].emission_energy_multiplier = 1.4 + 1.6 * hit * float((floori(_beats) + n) % 2 == 0)
	for n: int in _washes.size():
		_washes[n].light_energy = 3.4 + 3.4 * hit * float((floori(_beats) + n) % 2 == 0)


## Glasses, stools and lamps have shadows only for those who are near enough to see them.
func _shade_small(shaded: bool) -> void:
	if shaded == _small_shades:
		return
	_small_shades = shaded
	if _small.is_empty():
		for thing: Node in find_children("*", "MeshInstance3D", true, false):
			var shown := thing as MeshInstance3D
			if not folk.is_ancestor_of(shown) and shown.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and (shown.global_transform.basis * shown.get_aabb().size).length() < 3.0:
				_small.append(shown)
	for shown: MeshInstance3D in _small:
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shaded else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Whether the view has moved enough to show somebody else.
func _turned(view: Transform3D) -> bool:
	return view.origin.distance_squared_to(_rested_from.origin) > 0.25 or view.basis.z.dot(_rested_from.basis.z) < 0.99


## Whoever is well outside the picture keeps still until somebody looks.
func _rest_unseen(camera: Camera3D) -> void:
	var eye: Vector3 = camera.global_position
	for person: Person in folk.people:
		var off: Vector3 = person.global_position + Vector3.UP - eye
		var seen: bool = _far < DANCES and (off.length_squared() < 16.0 or Sight.covers(camera, person.global_position + Vector3.UP * 0.9, 2.5))
		var wanted: Node.ProcessMode = Node.PROCESS_MODE_INHERIT if seen else Node.PROCESS_MODE_DISABLED
		if person.process_mode != wanted:
			person.process_mode = wanted
		if not seen:
			person.shade(INF if _far >= DANCES else off.length())


# Building. Everything of one material becomes one mesh.

func _add(mesh: Mesh, where: Transform3D, material: Material) -> void:
	if not _tools.has(material):
		var fresh := SurfaceTool.new()
		fresh.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[material] = fresh
	(_tools[material] as SurfaceTool).append_from(mesh, 0, where)


func _put(at_: Vector3, size: Vector3, material: Material, turned: Basis = Basis.IDENTITY) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(mesh, Transform3D(turned, at_), material)


func _pole(foot: Vector3, top: Vector3, thick: float, material: Material, sides: int = 8) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = thick
	mesh.bottom_radius = thick
	mesh.height = foot.distance_to(top)
	mesh.radial_segments = sides
	mesh.rings = 1
	var up: Vector3 = (top - foot).normalized()
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	_add(mesh, Transform3D(Basis(side, up, side.cross(up)), (foot + top) * 0.5), material)


func _plate(at_: Vector3, radius: float, thick: float, material: Material) -> void:
	_pole(at_ - Vector3.UP * thick * 0.5, at_ + Vector3.UP * thick * 0.5, radius, material, 36)


## What nobody walks through.
func _stop(at_: Vector3, size: Vector3, turned: Basis = Basis.IDENTITY) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.transform = Transform3D(turned, at_)
	add_child(body)


func _lamp(at_: Vector3, colour: Color, power: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = at_
	lamp.light_color = colour
	lamp.light_energy = power
	lamp.omni_range = reach
	lamp.light_specular = 0.25 # no hard spots on the floor
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 70.0
	lamp.distance_fade_length = 20.0
	add_child(lamp)
	_lamps.append(lamp)
	return lamp


func _build_terrace() -> void:
	var wood: ShaderMaterial = _shaded(DECKING)
	var stone: ShaderMaterial = _shaded(STONE)
	var pale: StandardMaterial3D = _paint(Color(0.80, 0.76, 0.68), 0.7)
	_put(Vector3(0.0, -0.06, -DEEP * 0.5), Vector3(WIDE, 0.12, DEEP), wood)
	_put(Vector3(0.0, -2.12, -DEEP * 0.5), Vector3(WIDE - 0.2, 4.0, DEEP - 0.2), stone)
	_stop(Vector3(0.0, -1.5, -DEEP * 0.5), Vector3(WIDE, 3.0, DEEP))
	_put(Vector3(0.0, -0.08, -DEEP - 0.1), Vector3(WIDE + 0.4, 0.22, 0.25), pale)
	# The wall against the hill, on both sides of the steps.
	for side: float in [-1.0, 1.0]:
		var long: float = WIDE * 0.5 - 4.0
		_put(Vector3(side * (4.0 + long * 0.5), 0.9, 0.4), Vector3(long, 4.2, 0.8), stone)
		_put(Vector3(side * (4.0 + long * 0.5), 3.04, 0.4), Vector3(long + 0.1, 0.1, 0.95), pale)
		_stop(Vector3(side * (4.0 + long * 0.5), 1.4, 0.4), Vector3(long, 5.0, 0.8))
		_put(Vector3(side * (WIDE * 0.5 - 0.15), 0.0, -DEEP * 0.5), Vector3(0.3, 1.0, DEEP), stone)
		_put(Vector3(side * (WIDE * 0.5 - 0.15), 0.53, -DEEP * 0.5), Vector3(0.42, 0.07, DEEP), pale)
		_stop(Vector3(side * (WIDE * 0.5), 1.0, -DEEP * 0.5), Vector3(0.6, 3.0, DEEP))
		# Light that runs along the foot of the wall.
		_put(Vector3(side * (4.0 + long * 0.5), 0.10, -0.02), Vector3(long, 0.04, 0.03), _glow(Color(1.0, 0.55, 0.22), 2.0))
	# Glass towards the lake.
	var glass: StandardMaterial3D = _paint(Color(0.55, 0.80, 0.86, 0.16), 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var steel: StandardMaterial3D = _paint(Color(0.62, 0.63, 0.65), 0.25, 0.9)
	for n: int in 20:
		_put(Vector3(-19.0 + n * 2.0, 0.53, -DEEP + 0.12), Vector3(1.9, 0.86, 0.015), glass)
		_pole(Vector3(-20.0 + n * 2.0, 0.0, -DEEP + 0.12), Vector3(-20.0 + n * 2.0, 1.02, -DEEP + 0.12), 0.022, steel)
	_pole(Vector3(-20.0, 1.03, -DEEP + 0.12), Vector3(20.0, 1.03, -DEEP + 0.12), 0.026, steel)
	_stop(Vector3(0.0, 1.5, -DEEP + 0.1), Vector3(WIDE, 3.2, 0.2))


func _build_steps() -> void:
	var stone: ShaderMaterial = _shaded(STONE)
	var pale: StandardMaterial3D = _paint(Color(0.80, 0.76, 0.68), 0.7)
	var warm: StandardMaterial3D = _glow(Color(1.0, 0.60, 0.26), 2.2)
	var edge: StandardMaterial3D = _paint(Color(0.24, 0.20, 0.17), 0.8)
	var long: float = 8.0
	for n: int in STAIRS:
		var top: float = RISE * (n + 1) / STAIRS
		var z: float = long * (n + 0.5) / STAIRS
		_put(Vector3(0.0, top - 0.6, z), Vector3(8.0, 1.2, long / STAIRS), stone)
		_put(Vector3(0.0, top - 0.02, z - 0.02), Vector3(8.0, 0.05, long / STAIRS + 0.03), pale)
		_put(Vector3(0.0, top + 0.007, z - long / STAIRS * 0.5 + 0.02), Vector3(8.0, 0.006, 0.07), edge)
		if n % 3 == 1:
			_put(Vector3(0.0, top - 0.07, z - long / STAIRS * 0.5 - 0.012), Vector3(7.4, 0.022, 0.02), warm)
	var slope := Basis(Vector3.RIGHT, -atan2(RISE, long))
	_stop(slope * Vector3(0.0, -0.5, 0.0) + Vector3(0.0, RISE * 0.5 + 0.03, long * 0.5), Vector3(8.0, 1.0, sqrt(long * long + RISE * RISE)), slope)
	_put(Vector3(0.0, RISE - 0.75, long + 2.0), Vector3(9.6, 1.5, 4.0), stone)
	_put(Vector3(0.0, RISE - 0.01, long + 2.0), Vector3(9.6, 0.06, 4.0), pale)
	_stop(Vector3(0.0, RISE - 0.75, long + 2.0), Vector3(9.6, 1.5, 4.0))
	# A ramp from the car park up to the landing.
	var apron := Basis(Vector3.RIGHT, atan2(0.55, 2.6))
	_put(Vector3(0.0, RISE + 0.02, long + 4.0) + apron * Vector3(0.0, -0.3, 1.3), Vector3(9.6, 0.6, 2.7), pale, apron)
	_stop(Vector3(0.0, RISE + 0.02, long + 4.0) + apron * Vector3(0.0, -0.3, 1.3), Vector3(9.6, 0.6, 2.7), apron)
	for side: float in [-1.0, 1.0]:
		# Beds with walls beside the steps.
		_put(Vector3(side * 4.4, RISE * 0.5 + 0.2, long * 0.5 + 0.4), Vector3(0.8, RISE + 1.6, long - 0.8), stone)
		_stop(Vector3(side * 4.4, RISE * 0.5 + 0.7, long * 0.5 + 0.4), Vector3(0.8, RISE + 2.6, long - 0.8))
		# The gate.
		_put(Vector3(side * 4.4, RISE + 1.9, long + 3.0), Vector3(0.9, 3.8, 0.9), stone)
		_put(Vector3(side * 4.4, RISE + 3.85, long + 3.0), Vector3(1.1, 0.12, 1.1), pale)
		_put(Vector3(side * 3.93, RISE + 1.9, long + 3.0), Vector3(0.04, 3.4, 0.05), _strips[0])
		_stop(Vector3(side * 4.4, RISE + 1.9, long + 3.0), Vector3(0.9, 3.8, 0.9))
		_fire(Vector3(side * 4.4, RISE + 3.95, long + 3.0), 0.8)
	_put(Vector3(0.0, RISE + 3.45, long + 3.0), Vector3(8.0, 0.75, 0.3), _paint(Color(0.045, 0.04, 0.05), 0.5))
	_sign(CALLED.to_upper(), Vector3(0.0, RISE + 3.45, long + 3.2), 0.0, 0.62, Color(1.0, 0.36, 0.08), self)
	# Posts that let walkers through and nothing on wheels.
	var steel: StandardMaterial3D = _paint(Color(0.62, 0.63, 0.65), 0.25, 0.9)
	for n: int in 5:
		var x: float = -2.6 + n * 1.3
		_pole(Vector3(x, RISE, long + 3.4), Vector3(x, RISE + 0.9, long + 3.4), 0.07, steel, 14)
		_plate(Vector3(x, RISE + 0.8, long + 3.4), 0.075, 0.05, warm)
		_stop(Vector3(x, RISE + 0.5, long + 3.4), Vector3(0.14, 1.0, 0.14))
	_lamp(Vector3(0.0, RISE + 2.6, long + 1.0), Color(1.0, 0.62, 0.36), 2.4, 11.0)


func _build_pool() -> void:
	var pale: StandardMaterial3D = _paint(Color(0.86, 0.84, 0.78), 0.6)
	var middle_: Vector2 = POOL.get_center()
	var size: Vector2 = POOL.size
	_put(Vector3(middle_.x, 0.17, middle_.y), Vector3(size.x, 0.30, size.y), _shaded(WATER))
	for side: float in [-1.0, 1.0]:
		_put(Vector3(middle_.x, 0.21, middle_.y + side * (size.y * 0.5 + 0.25)), Vector3(size.x + 1.0, 0.42, 0.5), pale)
		_put(Vector3(middle_.x + side * (size.x * 0.5 + 0.25), 0.21, middle_.y), Vector3(0.5, 0.42, size.y), pale)
		_put(Vector3(middle_.x, 0.05, middle_.y + side * (size.y * 0.5 + 0.51)), Vector3(size.x + 1.0, 0.03, 0.02), _glow(Color(0.10, 0.75, 0.95), 2.0))
	_stop(Vector3(middle_.x, 0.7, middle_.y), Vector3(size.x + 1.0, 1.4, size.y + 1.0))
	_lamp(Vector3(middle_.x, 1.0, middle_.y), Color(0.20, 0.85, 1.0), 1.8, 7.0)
	# Loungers between the pool and the lake.
	var wood: StandardMaterial3D = _paint(Color(0.34, 0.20, 0.10), 0.6)
	var cloth: StandardMaterial3D = _paint(Color(0.90, 0.88, 0.82), 0.9)
	var warm: StandardMaterial3D = _paint(Color(0.86, 0.32, 0.10), 0.9)
	for n: int in 4:
		var x: float = -17.4 + n * 2.6
		_put(Vector3(x, 0.26, -20.6), Vector3(0.72, 0.08, 1.95), wood)
		for leg: int in 4:
			_put(Vector3(x + (0.3 if leg % 2 == 0 else -0.3), 0.12, -20.6 + (0.8 if leg < 2 else -0.8)), Vector3(0.06, 0.24, 0.06), wood)
		_put(Vector3(x, 0.35, -20.95), Vector3(0.66, 0.10, 1.25), cloth)
		_put(Vector3(x, 0.56, -19.98), Vector3(0.66, 0.10, 0.80), cloth, Basis(Vector3.RIGHT, -0.62))
		_put(Vector3(x, 0.74, -19.80), Vector3(0.50, 0.10, 0.24), warm, Basis(Vector3.RIGHT, -0.62))
		_stop(Vector3(x, 0.4, -20.5), Vector3(0.72, 0.8, 1.95))


func _build_round_bar() -> void:
	var wood: StandardMaterial3D = _paint(Color(0.30, 0.16, 0.08), 0.5)
	var top: StandardMaterial3D = _paint(Color(0.10, 0.08, 0.07), 0.12)
	var warm: StandardMaterial3D = _glow(Color(1.0, 0.52, 0.18), 2.4)
	var sides: int = 16
	# A ring of counter; one piece is left out at the back for the keeper.
	for n: int in sides:
		if n == 0:
			continue
		var turned := Basis(Vector3.UP, TAU * n / sides)
		var piece: float = 2.0 * 2.75 * tan(PI / sides)
		_put(ROUND_BAR + turned * Vector3(2.6, 0.52, 0.0), Vector3(0.3, 1.04, piece), wood, turned)
		_put(ROUND_BAR + turned * Vector3(2.6, 1.08, 0.0), Vector3(0.72, 0.06, piece * 1.12), top, turned)
		_put(ROUND_BAR + turned * Vector3(2.77, 0.93, 0.0), Vector3(0.02, 0.03, piece), warm, turned)
		_stop(ROUND_BAR + turned * Vector3(2.6, 0.6, 0.0), Vector3(0.6, 1.2, piece), turned)
		if n % 2 == 0:
			_bar_stool(ROUND_BAR + turned * Vector3(3.35, 0.0, 0.0))
	# The mast with shelves of bottles.
	_pole(ROUND_BAR, ROUND_BAR + Vector3.UP * 5.6, 0.16, wood, 12)
	_stop(ROUND_BAR + Vector3.UP, Vector3(1.0, 2.0, 1.0))
	var colours: Array[Color] = [Color(0.12, 0.40, 0.12), Color(0.55, 0.22, 0.05), Color(0.80, 0.80, 0.74), Color(0.60, 0.06, 0.07), Color(0.10, 0.20, 0.55)]
	var glasses: Array[StandardMaterial3D] = []
	for colour: Color in colours:
		var glass: StandardMaterial3D = _paint(colour, 0.08)
		glass.emission_enabled = true
		glass.emission = colour
		glass.emission_energy_multiplier = 0.35
		glasses.append(glass)
	for shelf: int in 3:
		var high: float = 0.95 + shelf * 0.42
		_plate(ROUND_BAR + Vector3.UP * high, 0.62 - shelf * 0.08, 0.04, top)
		_plate(ROUND_BAR + Vector3.UP * (high + 0.022), 0.40 - shelf * 0.08, 0.012, warm)
		for n: int in 18:
			var foot: Vector3 = ROUND_BAR + Basis(Vector3.UP, TAU * n / 18.0) * Vector3(0.53 - shelf * 0.08, high + 0.02, 0.0)
			var glass: StandardMaterial3D = glasses[(n * 3 + shelf) % glasses.size()]
			_pole(foot, foot + Vector3.UP * 0.20, 0.034, glass)
			_pole(foot + Vector3.UP * 0.2, foot + Vector3.UP * 0.30, 0.014, glass)
	# The roof of grass on eight posts.
	for n: int in 8:
		var way: Vector3 = Basis(Vector3.UP, TAU * (n + 0.5) / 8.0) * Vector3.RIGHT
		_pole(ROUND_BAR + way * 4.5, ROUND_BAR + way * 4.5 + Vector3.UP * 3.1, 0.09, wood, 10)
		_pole(ROUND_BAR + way * 5.2 + Vector3.UP * 2.72, ROUND_BAR + Vector3.UP * 5.75, 0.05, wood, 6)
		_stop(ROUND_BAR + way * 4.5 + Vector3.UP, Vector3(0.18, 2.0, 0.18))
		_plate(ROUND_BAR + way * 2.6 + Vector3.UP * 2.42, 0.13, 0.22, warm)
		_pole(ROUND_BAR + way * 2.6 + Vector3.UP * 2.5, ROUND_BAR + way * 2.6 + Vector3.UP * 4.2, 0.008, top, 4)
	_roof(ROUND_BAR + Vector3.UP * 2.7, 5.7, 3.3)
	for n: int in 2:
		_lamp(ROUND_BAR + Vector3(-1.9 + n * 3.8, 2.2, 0.0), Color(1.0, 0.64, 0.34), 2.0, 6.5)


func _bar_stool(at_: Vector3) -> void:
	var steel: StandardMaterial3D = _paint(Color(0.5, 0.5, 0.52), 0.25, 0.9)
	_plate(at_ + Vector3.UP * 0.74, 0.18, 0.07, _paint(Color(0.80, 0.30, 0.10), 0.6))
	_pole(at_, at_ + Vector3.UP * 0.72, 0.025, steel)
	_plate(at_ + Vector3.UP * 0.012, 0.20, 0.024, steel)


## A cone of thatch, a little hollow, with a ragged eave.
func _roof(eave: Vector3, radius: float, high: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: int = 6
	var parts: int = 40
	for ring: int in rings:
		for n: int in parts:
			var corners: Array[Vector3] = []
			var marks: Array[Vector2] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var up: float = float(ring + c.y) / rings
				var turn: float = TAU * (n + c.x) / parts
				var out: float = radius * (1.0 - up)
				var drop: float = 0.16 * absf(sin(turn * 17.0)) if ring + c.y == 0 else 0.0
				corners.append(eave + Vector3(cos(turn) * out, high * (0.82 * up + 0.18 * up * up) - drop, sin(turn) * out))
				marks.append(Vector2(turn * radius, up * sqrt(radius * radius + high * high)))
			for i: int in [0, 2, 1, 0, 3, 2]:
				tool.set_uv(marks[i])
				tool.add_vertex(corners[i])
	tool.generate_normals()
	var shown := MeshInstance3D.new()
	shown.mesh = tool.commit()
	var straw := ShaderMaterial.new()
	straw.shader = load("res://world/city/thatch.gdshader")
	shown.material_override = straw
	add_child(shown)


func _build_floor() -> void:
	var dark: StandardMaterial3D = _paint(Color(0.035, 0.035, 0.04), 0.5)
	var steel: StandardMaterial3D = _paint(Color(0.45, 0.46, 0.48), 0.3, 0.9)
	var tiles := Shader.new()
	tiles.code = TILES
	_tiles.shader = tiles
	var plane := PlaneMesh.new()
	plane.size = DANCE.size
	var lit := MeshInstance3D.new()
	lit.mesh = plane
	lit.material_override = _tiles
	lit.position = Vector3(DANCE.get_center().x, 0.015, DANCE.get_center().y)
	add_child(lit)
	# The stage at the water, low enough to see the lake over it.
	_put(Vector3(0.0, 0.3, -21.2), Vector3(9.0, 0.6, 3.2), dark)
	_stop(Vector3(0.0, 0.3, -21.2), Vector3(9.0, 0.6, 3.2))
	_put(Vector3(0.0, 0.52, -19.59), Vector3(9.0, 0.05, 0.03), _strips[1])
	_put(Vector3(0.0, 1.1, -20.6), Vector3(2.6, 1.0, 0.6), dark)
	_stop(Vector3(0.0, 1.1, -20.6), Vector3(2.6, 1.6, 0.6))
	for n: int in 5:
		_put(Vector3(0.0, 0.75 + n * 0.17, -20.29), Vector3(2.4 - n * 0.36, 0.045, 0.02), _strips[n % 2])
	for side: float in [-1.0, 1.0]:
		_plate(Vector3(side * 0.62, 1.62, -20.6), 0.17, 0.03, steel)
		for n: int in 3:
			_put(Vector3(side * 5.6, 0.62 + n * 1.22, -20.9), Vector3(1.05, 1.18, 0.9), dark)
			_put(Vector3(side * 5.6, 0.62 + n * 1.22, -20.44), Vector3(0.85, 0.98, 0.03), _paint(Color(0.09, 0.09, 0.10), 0.95))
		_stop(Vector3(side * 5.6, 1.8, -20.9), Vector3(1.05, 3.6, 0.9))
	# Three rings of light over the stage, one inside the other: the sun going down.
	for ring: int in 3:
		var parts: int = 28
		var wide: float = 4.4 - ring * 0.75
		for n: int in parts:
			var a: float = PI * n / parts
			var b: float = PI * (n + 1) / parts
			var foot := Vector3(cos(a) * wide, 0.6 + sin(a) * wide, -22.5)
			var end := Vector3(cos(b) * wide, 0.6 + sin(b) * wide, -22.5)
			_pole(foot, end, 0.075, steel, 8)
			_pole(foot + Vector3.BACK * 0.09, end + Vector3.BACK * 0.09, 0.028, _glow([Color(1.0, 0.12, 0.30), Color(1.0, 0.38, 0.06), Color(1.0, 0.72, 0.20)][ring], 2.8), 6)
	for n: int in 2:
		var wash: OmniLight3D = _lamp(Vector3(-3.2 + n * 6.4, 3.2, -13.0), LAMPS[n].lerp(Color.WHITE, 0.22), 2.0, 10.0)
		_washes.append(wash)
	_lamp(Vector3(0.0, 3.7, -8.2), Color(1.0, 0.80, 0.62), 3.4, 10.0)
	_lamp(Vector3(0.4, 4.2, -12.4), Color(1.0, 0.78, 0.66), 2.6, 9.0)
	_build_frame()
	# Strings of bulbs from post to post.
	var wood: StandardMaterial3D = _paint(Color(0.20, 0.12, 0.07), 0.7)
	var bulb: StandardMaterial3D = _glow(Color(1.0, 0.70, 0.34), 3.0)
	var posts: Array[Vector3] = []
	for z: float in [-5.2, -11.4, -17.6]:
		for x: float in [-6.4, 6.4]:
			posts.append(Vector3(x, 4.3, z))
			_pole(Vector3(x, 0.0, z), Vector3(x, 4.4, z), 0.055, wood)
			_stop(Vector3(x, 1.0, z), Vector3(0.14, 2.0, 0.14))
	for line: Vector2i in [Vector2i(0, 1), Vector2i(2, 3), Vector2i(4, 5), Vector2i(0, 3), Vector2i(1, 2), Vector2i(2, 5), Vector2i(3, 4)]:
		var before: Vector3 = posts[line.x]
		for n: int in range(1, 15):
			var part: float = n / 14.0
			var here: Vector3 = posts[line.x].lerp(posts[line.y], part) + Vector3.DOWN * 0.75 * 4.0 * part * (1.0 - part)
			_pole(before, here, 0.008, wood, 4)
			if n < 14:
				var ball := SphereMesh.new()
				ball.radius = 0.045
				ball.height = 0.09
				ball.radial_segments = 8
				ball.rings = 4
				_add(ball, Transform3D(Basis.IDENTITY, here + Vector3.DOWN * 0.05), bulb)
			before = here


## The white frame over the floor, with squares of green light, plants in them, and lanterns.
func _build_frame() -> void:
	var white: StandardMaterial3D = _paint(Color(0.78, 0.78, 0.76), 0.5)
	var neon: StandardMaterial3D = _glow(Color(0.04, 1.0, 0.22), 2.6)
	var leaf: StandardMaterial3D = _paint(Color(0.07, 0.17, 0.04), 0.8)
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bulb: StandardMaterial3D = _glow(Color(1.0, 0.60, 0.22), 3.4)
	var low: float = 4.45
	var high: float = 4.85
	var beams: Array = []
	for z: float in [-5.2, -11.4, -17.6]:
		beams.append([Vector3(-6.4, 0.0, z), Vector3(6.4, 0.0, z), 16])
	for x: float in [-6.4, 6.4]:
		beams.append([Vector3(x, 0.0, -5.2), Vector3(x, 0.0, -17.6), 16])
	for beam: Array in beams:
		_pole(beam[0] + Vector3.UP * low, beam[1] + Vector3.UP * low, 0.035, white, 6)
		_pole(beam[0] + Vector3.UP * high, beam[1] + Vector3.UP * high, 0.035, white, 6)
		for n: int in int(beam[2]):
			var a: Vector3 = (beam[0] as Vector3).lerp(beam[1], float(n) / beam[2])
			var b: Vector3 = (beam[0] as Vector3).lerp(beam[1], float(n + 1) / beam[2])
			_pole(a + Vector3.UP * (low if n % 2 == 0 else high), b + Vector3.UP * (high if n % 2 == 0 else low), 0.016, white, 5)
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	for square: Vector2 in [Vector2(-3.2, -8.3), Vector2(3.2, -8.3), Vector2(-3.2, -14.5), Vector2(3.2, -14.5)]:
		var middle := Vector3(square.x, low - 0.02, square.y)
		for side: float in [-1.0, 1.0]:
			_put(middle + Vector3(0.0, 0.0, side * 1.0), Vector3(3.6, 0.05, 0.05), neon)
			_put(middle + Vector3(side * 1.8, 0.0, 0.0), Vector3(0.05, 0.05, 2.0), neon)
			_pole(middle + Vector3(side * 1.8, 0.02, -3.1 if square.y < -11.4 else 3.1), middle + Vector3(side * 1.8, 0.02, 3.1 if square.y < -11.4 else -3.1), 0.02, white, 5)
		for n: int in 170:
			var at_ := middle + Vector3(dice.randf_range(-1.7, 1.7), dice.randf_range(-0.16, 0.10), dice.randf_range(-0.9, 0.9))
			_put(at_, Vector3(dice.randf_range(0.10, 0.22), 0.003, dice.randf_range(0.05, 0.10)), leaf, Basis.from_euler(Vector3(dice.randf_range(-0.9, 0.9), dice.randf() * TAU, dice.randf_range(-0.9, 0.9))))
	for n: int in 6:
		var hangs := Vector3(-4.8 + 4.8 * (n % 3), low, [-6.6, -16.4][n / 3])
		_pole(hangs, hangs + Vector3.DOWN * 0.5, 0.006, leaf, 4)
		var ball := SphereMesh.new()
		ball.radius = 0.13
		ball.height = 0.24
		ball.radial_segments = 12
		ball.rings = 6
		_add(ball, Transform3D(Basis.IDENTITY, hangs + Vector3.DOWN * 0.6), bulb)


## High tables with what people drink on them, where friends stand who do not dance just now.
func _build_tables() -> void:
	var top: StandardMaterial3D = _paint(Color(0.62, 0.46, 0.28), 0.35)
	var steel: StandardMaterial3D = _paint(Color(0.05, 0.05, 0.055), 0.4, 0.6)
	var brown: StandardMaterial3D = _paint(Color(0.22, 0.09, 0.02), 0.08)
	var green: StandardMaterial3D = _paint(Color(0.03, 0.20, 0.06), 0.08)
	var clear: StandardMaterial3D = _paint(Color(0.30, 0.52, 0.66), 0.05)
	for t: int in TABLES.size():
		var foot := Vector3(TABLES[t].x, 0.0, TABLES[t].y)
		_plate(foot + Vector3.UP * 1.06, 0.36, 0.035, top)
		_pole(foot, foot + Vector3.UP * 1.05, 0.035, steel)
		_plate(foot + Vector3.UP * 0.015, 0.24, 0.03, steel)
		_stop(foot + Vector3.UP * 0.55, Vector3(0.42, 1.1, 0.42))
		for n: int in 9:
			var on: Vector3 = foot + Vector3.UP * 1.075 + Basis(Vector3.UP, n * 2.4 + t) * Vector3(0.06 + 0.026 * n, 0.0, 0.0)
			var glass: StandardMaterial3D = [brown, green, brown, clear][(n + t) % 4]
			_pole(on, on + Vector3.UP * 0.15, 0.030, glass)
			_pole(on + Vector3.UP * 0.15, on + Vector3.UP * 0.235, 0.013, glass, 6)


func _build_lounges() -> void:
	var wood: StandardMaterial3D = _paint(Color(0.34, 0.20, 0.10), 0.6)
	var cloth: StandardMaterial3D = _paint(Color(0.88, 0.85, 0.78), 0.95)
	var warm: StandardMaterial3D = _paint(Color(0.86, 0.32, 0.10), 0.95)
	var veil: StandardMaterial3D = _paint(Color(0.96, 0.94, 0.90, 0.82), 0.95)
	veil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	veil.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Cabanas under the wall, open to the lake.
	for n: int in 3:
		var x: float = -16.7 + n * 2.9 * 1.0
		if n == 1:
			x = -13.8
		for side: float in [-1.0, 1.0]:
			for z: float in [-0.35, -3.1]:
				_put(Vector3(x + side * 1.35, 1.25, z), Vector3(0.09, 2.5, 0.09), wood)
			_put(Vector3(x + side * 1.35, 2.5, -1.72), Vector3(0.09, 0.10, 2.9), wood)
			# Curtains, tied back, in folds.
			for fold: int in 7:
				_put(Vector3(x + side * (1.26 - 0.055 * fold), 1.25, -3.1 + 0.04 * (fold % 2)), Vector3(0.065, 2.36, 0.012), veil, Basis(Vector3.UP, 0.6 * (fold % 2) - 0.3))
		for z: float in [-0.35, -3.1]:
			_put(Vector3(x, 2.5, z), Vector3(2.8, 0.10, 0.09), wood)
		_put(Vector3(x, 2.58, -1.72), Vector3(3.0, 0.05, 3.1), cloth)
		_sofa(Vector3(x, 0.0, -1.55), 0.0, 2.2, cloth, warm)
		_put(Vector3(x, 0.30, -2.75), Vector3(0.9, 0.05, 0.5), wood)
		_plate(Vector3(x, 0.38, -2.75), 0.05, 0.12, _glow(Color(1.0, 0.55, 0.18), 2.6))
	_lamp(Vector3(-13.8, 1.9, -3.2), Color(1.0, 0.66, 0.38), 1.6, 7.0)
	# Sofas round two bowls of fire, by the water.
	for n: int in 2:
		var x: float = 11.2 + n * 5.4
		_fire(Vector3(x, 0.55, -18.3), 1.0)
		_plate(Vector3(x, 0.27, -18.3), 0.42, 0.54, _paint(Color(0.10, 0.09, 0.09), 0.8))
		_stop(Vector3(x, 0.4, -18.3), Vector3(0.8, 0.8, 0.8))
		_sofa(Vector3(x + 0.9, 0.0, -20.2), PI, 2.4, cloth, warm)
		_sofa(Vector3(x + 2.0, 0.0, -17.6), PI * 0.5, 1.6, cloth, warm)


## turned 0: somebody on it looks to -z.
func _sofa(at_: Vector3, turned: float, wide: float, cloth: Material, cushion: Material) -> void:
	var way := Basis(Vector3.UP, turned)
	_put(at_ + way * Vector3(0.0, 0.22, 0.0), Vector3(wide, 0.40, 0.85), cloth, way)
	_put(at_ + way * Vector3(0.0, 0.60, 0.36), Vector3(wide, 0.55, 0.20), cloth, way)
	for side: float in [-1.0, 1.0]:
		_put(at_ + way * Vector3(side * (wide * 0.5 - 0.08), 0.42, 0.0), Vector3(0.16, 0.42, 0.85), cloth, way)
		_put(at_ + way * Vector3(side * (wide * 0.5 - 0.38), 0.60, 0.20), Vector3(0.38, 0.36, 0.13), cushion, way * Basis(Vector3.RIGHT, 0.25))
	_stop(at_ + way * Vector3(0.0, 0.42, 0.0), Vector3(wide, 0.84, 0.85), way)


func _fire(at_: Vector3, size: float) -> void:
	_plate(at_ + Vector3.UP * 0.03, 0.40 * size, 0.10, _paint(Color(0.16, 0.13, 0.11), 0.4, 0.7))
	_plate(at_ + Vector3.UP * 0.085, 0.33 * size, 0.02, _glow(Color(1.0, 0.30, 0.05), 2.6))
	var burning: ShaderMaterial = _shaded(FLAME)
	for n: int in 3:
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = 0.24 * size * (1.0 - n * 0.22)
		mesh.top_radius = 0.0
		mesh.height = 0.85 * size * (1.0 - n * 0.2)
		mesh.cap_bottom = false
		mesh.radial_segments = 14
		mesh.rings = 6
		var shown := MeshInstance3D.new()
		shown.mesh = mesh
		shown.material_override = burning
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.position = at_ + Vector3((n - 1) * 0.10 * size, 0.08 + mesh.height * 0.5, (n % 2) * 0.09 * size)
		add_child(shown)
	_lamp(at_ + Vector3.UP * 0.7, Color(1.0, 0.45, 0.14), 1.8 * size, 6.0 * size)


func _build_palms(ground_at: Callable = Callable()) -> void:
	var palm: ArrayMesh = _palm()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = palm
	var feet: Array[Vector3] = [Vector3(-19.0, 0.0, -9.6), Vector3(-7.4, 0.0, -18.6), Vector3(18.8, 0.0, -13.6), Vector3(7.4, 0.0, -1.2), Vector3(-7.0, 0.0, -1.4),
		Vector3(-6.6, RISE, 11.4), Vector3(6.6, RISE, 11.4), Vector3(-13.0, RISE, 11.4), Vector3(13.0, RISE, 11.4), Vector3(-19.4, 0.0, -21.0)]
	many.instance_count = feet.size()
	var pot: StandardMaterial3D = _paint(Color(0.72, 0.66, 0.56), 0.8)
	for n: int in feet.size():
		var foot: Vector3 = feet[n]
		# Seat the four outer approach pots on the sloped ground instead of floating at RISE.
		if ground_at.is_valid() and foot.z > 10.0:
			var wp: Vector3 = global_transform * foot
			foot.y = (global_transform.affine_inverse() * Vector3(wp.x, float(ground_at.call(wp)), wp.z)).y
		many.set_instance_transform(n, Transform3D(Basis(Vector3.UP, n * 2.1).scaled(Vector3.ONE * (0.82 + 0.09 * (n * 5 % 4))), foot))
		_plate(foot + Vector3.UP * 0.05, 0.55, 0.7, pot)
		_plate(foot + Vector3.UP * 0.41, 0.48, 0.02, _paint(Color(0.10, 0.07, 0.05), 1.0))
		_stop(foot + Vector3.UP * 0.6, Vector3(0.9, 1.6, 0.9))
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	add_child(shown)


## A palm of 5.5 m: a leaning trunk, and leaves that rise, bend over and hang.
static func _palm() -> ArrayMesh:
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk: Callable = func(up: float) -> Vector3: return Vector3(0.55 * up * up, 5.2 * up, 0.0)
	for n: int in 26:
		var foot: Vector3 = trunk.call(n / 26.0)
		var top: Vector3 = trunk.call((n + 1) / 26.0)
		var ring := CylinderMesh.new()
		ring.bottom_radius = lerpf(0.17, 0.095, n / 26.0)
		ring.top_radius = ring.bottom_radius * 1.13
		ring.height = foot.distance_to(top) * 1.05
		ring.radial_segments = 9
		ring.rings = 1
		var up: Vector3 = (top - foot).normalized()
		bark.append_from(ring, 0, Transform3D(Basis(up.cross(Vector3.BACK).normalized(), up, Vector3.BACK), (foot + top) * 0.5))
	var leaf := SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown: Vector3 = trunk.call(1.0)
	for n: int in 17:
		var way: Vector3 = Basis(Vector3.UP, n * 2.399) * Vector3.RIGHT
		var side: Vector3 = way.cross(Vector3.UP)
		var lift: float = 1.15 - 1.25 * (n / 17.0)
		var spine: Callable = func(t: float) -> Vector3: return crown + way * (2.7 * t * (1.0 - 0.18 * t)) + Vector3.UP * (lift * 1.9 * t - 2.1 * t * t)
		for k: int in 22:
			var t: float = 0.10 + 0.9 * k / 22.0
			var root: Vector3 = spine.call(t)
			var next: Vector3 = spine.call(minf(t + 0.03, 1.0))
			var long: float = 0.72 * sin(PI * clampf(t * 0.86 + 0.12, 0.0, 1.0))
			for hand: float in [-1.0, 1.0]:
				var tip: Vector3 = root + side * hand * long * 0.86 + (next - root).normalized() * long * 0.55 + Vector3.DOWN * long * 0.42
				var normal: Vector3 = (next - root).cross(tip - root).normalized()
				if normal.y < 0.0:
					normal = -normal
				for corner: Vector3 in [root, next, tip]:
					leaf.set_normal((normal + Vector3.UP * 0.6).normalized())
					leaf.set_uv(Vector2(t, 0.0))
					leaf.add_vertex(corner)
	var mesh: ArrayMesh = bark.commit()
	mesh = leaf.commit(mesh)
	mesh.surface_set_material(0, _paint(Color(0.36, 0.29, 0.22), 0.95))
	var green: StandardMaterial3D = _paint(Color(0.13, 0.27, 0.07), 0.6)
	green.cull_mode = BaseMaterial3D.CULL_DISABLED
	green.backlight_enabled = true
	green.backlight = Color(0.10, 0.18, 0.03)
	mesh.surface_set_material(1, green)
	return mesh
