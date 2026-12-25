class_name Club
extends Node3D
## Taa Nane, "eight lights": the club in the street above the pier, an invented place. The room lies far
## above the lake, where nobody sees it, and has its own light. front() is what stands in the street.

const TITLE: String = "Taa Nane"
const ROOM: Vector3 = Vector3(18.0, 4.5, 14.0)
const FLOOR: Rect2 = Rect2(-3.5, -4.6, 9.0, 7.2) ## the dance floor, x and z
const DOOR: Vector3 = Vector3(-5.5, 0.0, 6.3) ## where one comes in, facing -z
const BAR: Vector3 = Vector3(-6.4, 0.0, -1.0) ## where one is served
const LOOKS: Array[String] = ["woman7_c", "man4_c", "woman6_c", "man_c", "woman4_c", "man6_c", "woman5_c", "man2_c", "woman_c", "woman2_c", "man3_c",
	"woman3_c", "man4_b", "woman7", "man7_c", "woman4", "woman6_b", "man6_b", "woman2_b", "woman7_b", "woman5", "woman3", "woman4_b"]
## Rings of friends who dance: x, z and how many. They leave the middle free, for the player's dance.
const CIRCLES: Array[Vector3] = [Vector3(-1.2, -1.9, 4), Vector3(1.1, -2.4, 5), Vector3(3.6, -1.9, 5), Vector3(3.5, 0.7, 4)]
## x, z of the guests who do not dance.
const SPOTS: Array[Vector2] = [Vector2(-6.0, -4.1), Vector2(-5.9, 2.4), Vector2(6.6, 1.2), Vector2(8.36, -0.75), Vector2(8.36, 3.0)]
const HATS: Dictionary = {"man_c": [ClubWear.Hat.BUCKET, Color(0.60, 0.04, 0.05)], "man4_c": [ClubWear.Hat.CAP, Color(0.03, 0.03, 0.035)],
	"man2_c": [ClubWear.Hat.BUCKET, Color(0.80, 0.79, 0.74)], "man4_b": [ClubWear.Hat.CAP, Color(0.62, 0.04, 0.05)]}
const DANCING: int = 18 ## in all the rings
const SITTING: int = 2 ## the last ones, on the sofas
const LAMPS: Array[Color] = [Color(1.0, 0.12, 0.42), Color(0.10, 0.45, 1.0), Color(1.0, 0.55, 0.08), Color(0.50, 0.15, 1.0)]
const SONG_BEATS: float = 128.0 ## until the next song

const TILES: String = "
shader_type spatial;
uniform float beat = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec3 hue(float h) { return 0.5 + 0.5 * cos(6.28318 * (h + vec3(0.0, 0.33, 0.67))); }
void fragment() {
	vec2 at = UV * vec2(10.0, 8.0);
	vec2 tile = floor(at);
	vec2 in_tile = abs(fract(at) - 0.5);
	float edge = 1.0 - smoothstep(0.44, 0.47, max(in_tile.x, in_tile.y));
	float now = floor(beat);
	float lit = step(0.52, hash(tile + now * 1.7));
	float before = step(0.52, hash(tile + (now - 1.0) * 1.7));
	float part = fract(beat);
	float glow = mix(before * exp(-part * 5.0) * 0.5, 0.0, lit) + lit * (0.35 + 0.65 * exp(-part * 2.5));
	vec3 tone = mix(vec3(1.0, 0.10, 0.45), vec3(0.08, 0.35, 1.0), hash(tile * 3.1 + floor(beat / 16.0)));
	tone = mix(tone, hue(beat / 32.0), 0.25);
	ALBEDO = vec3(0.025);
	ROUGHNESS = 0.18;
	EMISSION = tone * edge * (0.03 + glow * 0.75);
}"
const BOARDS: String = "
shader_type spatial;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
varying vec3 place;
void vertex() { place = VERTEX; }
void fragment() {
	vec2 at = vec2(place.z / 0.16, place.x / 1.9);
	float row = floor(at.x);
	at.y += hash(vec2(row, 3.0));
	vec2 inside = fract(at);
	float tone = hash(vec2(row, floor(at.y)));
	float grain = hash(floor(vec2(place.z * 420.0, place.x * 9.0 + tone * 40.0))) * 0.5 + hash(floor(vec2(place.z * 130.0, place.x * 3.0 + tone * 9.0))) * 0.5;
	float gap = smoothstep(0.0, 0.035, min(inside.x, 1.0 - inside.x)) * smoothstep(0.0, 0.004, min(inside.y, 1.0 - inside.y));
	ALBEDO = mix(vec3(0.085, 0.040, 0.020), vec3(0.17, 0.085, 0.045), tone * 0.7 + grain * 0.3) * mix(0.25, 1.0, gap);
	ROUGHNESS = 0.30 + 0.12 * grain;
	SPECULAR = 0.4;
}"
const BRICKS: String = "
shader_type spatial;
// Old bricks, painted dark, with the paint worn off here and there.
varying vec3 place;
varying vec3 out_of;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { place = VERTEX; out_of = abs(NORMAL); }
void fragment() {
	vec2 at = vec2(out_of.x > 0.5 ? place.z : place.x, place.y) / vec2(0.23, 0.075);
	float row = floor(at.y);
	at.x += 0.5 * mod(row, 2.0);
	vec2 one = floor(at);
	vec2 inside = fract(at);
	vec2 edge = min(inside, 1.0 - inside) * vec2(0.23, 0.075);
	float soft = max(fwidth(at.y) * 0.075, 0.001);
	float ragged = noise(at * vec2(9.0, 4.0)) * 0.004;
	float brick = smoothstep(0.004, 0.006 + soft, min(edge.x, edge.y) + ragged - 0.002);
	float tone = hash(one);
	float worn = smoothstep(0.55, 0.75, noise(at * vec2(0.13, 0.05) + 3.0) * 0.7 + noise(at * vec2(1.1, 0.9)) * 0.3);
	vec3 paint = vec3(0.115, 0.075, 0.125) * (0.75 + 0.5 * tone);
	vec3 bare = mix(vec3(0.26, 0.10, 0.065), vec3(0.17, 0.075, 0.06), tone);
	ALBEDO = mix(vec3(0.045, 0.036, 0.045), mix(paint, bare, worn), brick) * (0.85 + 0.3 * noise(at * vec2(14.0, 6.0)));
	ROUGHNESS = mix(0.95, mix(0.55, 0.9, worn), brick);
	SPECULAR = 0.35;
}"
const PLANK: String = "
shader_type spatial;
// One upright board: long grain that bends round a knot here and there.
varying vec3 place;
varying flat float own;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { place = VERTEX; own = hash(floor(NODE_POSITION_WORLD.xz * 10.0)); }
void fragment() {
	vec2 at = vec2(place.x + place.z, place.y) + own * vec2(7.0, 31.0);
	float bend = noise(at * vec2(5.0, 1.1)) * 0.10;
	float rings = 0.5 + 0.5 * sin((at.x + bend) * 95.0);
	float fibre = noise(at * vec2(260.0, 5.0));
	float tone = 0.35 * rings + 0.40 * fibre + 0.25 * own;
	ALBEDO = mix(vec3(0.115, 0.052, 0.028), vec3(0.30, 0.165, 0.095), tone);
	ROUGHNESS = 0.42 + 0.2 * fibre;
	SPECULAR = 0.4;
}"
const PANES: String = "
shader_type spatial;
uniform float seed = 0.0;
void fragment() {
	// Frosted glass with the lights of the dance floor moving behind it.
	vec2 at = (UV - 0.5) * vec2(3.0, 1.0);
	vec3 light = vec3(0.05, 0.02, 0.09);
	for (int n = 0; n < 4; n++) {
		float t = TIME * (0.35 + 0.11 * float(n)) + float(n) * 1.9 + seed;
		vec2 off = at - vec2(sin(t) * 1.25, 0.25 * cos(t * 1.7) - 0.1);
		vec3 tone = 0.5 + 0.5 * cos(6.28318 * (0.17 * float(n) + vec3(0.93, 0.55, 0.62)));
		light += tone * exp(-dot(off, off) * 5.0) * 0.55;
	}
	light *= 0.75 + 0.25 * sin(TIME * 11.7);
	ALBEDO = vec3(0.06, 0.05, 0.08);
	ROUGHNESS = 0.25;
	EMISSION = light;
}"
const BEAM: String = "
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tone : source_color;
uniform float power = 1.0;
varying vec3 world;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float along = 1.0 - UV.y * 2.0; // the side has the upper half of the picture
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	// Haze that drifts through the light, and an end that is lost in it.
	float haze = 0.55 + 0.9 * noise(world.xz * 1.6 + vec2(TIME * 0.17, world.y * 2.2 - TIME * 0.11)) * noise(world.zy * 3.1 - TIME * 0.13);
	float fades = pow(clamp(along, 0.0, 1.0), 1.7) * smoothstep(0.0, 0.35, along);
	ALBEDO = tone * power * 0.21 * haze * pow(face, 2.4) * fades * smoothstep(0.4, 2.5, -VERTEX.z);
}"

var folk: Townsfolk
var dancers: Array[Dancer] = []
var bpm: float = 112.0

var _beats: float = 0.0
var _song: int = 0
var _music: AudioStreamPlayer
var _tiles := ShaderMaterial.new()
var _spots: Array[SpotLight3D] = []
var _beams: Array[ShaderMaterial] = []
var _washes: Array[OmniLight3D] = []
var _strips: Array[StandardMaterial3D] = []
var _ball: MeshInstance3D
var _near_light: OmniLight3D ## by the camera, so that whoever is close can be seen


## known: number -> Acquaintance, as for the people on the pier. songs: whether the music plays.
func setup(known: Dictionary, songs: bool) -> void:
	_build_room()
	_build_bar()
	_build_stage()
	_build_seats()
	_build_lights()
	folk = Townsfolk.new()
	folk.looks = LOOKS
	add_child(folk)
	var spots: PackedVector3Array = []
	var places: Array[Vector4] = in_rings(CIRCLES)
	for place: Vector4 in places:
		spots.append(global_transform * Vector3(place.x, 0.0, place.y))
	for spot: Vector2 in SPOTS:
		spots.append(global_transform * Vector3(spot.x, 0.0, spot.y))
	folk.setup(&"taa_nane", spots, global_transform * Vector3(1.0, 0.0, -1.0), known)
	for n: int in DANCING:
		var dancer: Dancer = Dancer.of(folk.people[n], beat, n)
		folk.people[n].rotation.y = places[n].z
		_join(dancer, n, int(places[n].w))
	_hats()
	for n: int in range(spots.size() - SITTING, spots.size()):
		folk.people[n].rotation.y = PI * 0.5
		folk.people[n].seat = 0.46
		folk.people[n].sitting = true
		folk.people[n].motion.pastime.allowed = false
	# The one who plays the music, and the one behind the bar.
	var dj := Person.new()
	add_child(dj)
	dj.setup_as("man2")
	dj.position = Vector3(1.0, 0.45, -6.15)
	dj.rotation.y = PI
	var plays: Dancer = Dancer.of(dj, beat, 3)
	plays.energy = 0.6
	plays.on = true
	dancers.append(plays)
	var keeper := Person.new()
	add_child(keeper)
	keeper.setup_as("woman2")
	keeper.position = Vector3(-8.05, 0.0, -1.0)
	keeper.rotation.y = -PI * 0.5
	_music = AudioStreamPlayer.new()
	_music.volume_db = -9.0
	add_child(_music)
	_start_song(songs)


## Where friends in rings stand: x, z, which way they look, and the ring's number.
static func in_rings(rings: Array[Vector3]) -> Array[Vector4]:
	var places: Array[Vector4] = []
	for r: int in rings.size():
		var many: int = int(rings[r].z)
		var wide: float = 0.36 / sin(PI / many) # so that neighbours are some 0.7 m apart
		for n: int in many:
			var angle: float = TAU * (n + 0.35 * r) / many + 0.16 * sin(n * 5.0 + r)
			var off := Vector2(sin(angle), cos(angle)) * (wide + 0.07 * sin(n * 3.0 + r * 2.0))
			# To the friends, and half to whoever plays, who stands towards -z.
			var looks: Vector2 = -off.normalized() + Vector2(0.0, -0.55)
			places.append(Vector4(rings[r].x + off.x, rings[r].y + off.y, atan2(-looks.x, -looks.y), r))
	return places


func _join(dancer: Dancer, n: int, ring: int) -> void:
	dancer.join(ring)
	dancer.energy = 0.85 + 0.09 * (n * 7 % 5)
	if n % 5 == 2:
		dancer.phone = n % 2
		ClubWear.phone(folk.people[n], n % 2)
	dancers.append(dancer)
	dancer.on = true


func _hats() -> void:
	for n: int in folk.people.size():
		var hat: Array = HATS.get(folk.look_of(n), [])
		if not hat.is_empty():
			ClubWear.hat(folk.people[n], hat[0], hat[1])


func _start_song(aloud: bool) -> void:
	var called: StringName = ClubMusic.SONGS.keys()[_song % ClubMusic.SONGS.size()]
	bpm = ClubMusic.SONGS[called]
	_beats = 0.0
	if aloud:
		_music.stream = song(called)
		_music.play()


static func song(called: StringName) -> AudioStreamWAV:
	var stream := load("res://assets/audio/%s.wav" % called) as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	return stream


## Beats since the song began.
func beat() -> float:
	return _beats


## Seconds from the nearest second beat, on which one steps; and that beat's number.
func off_step() -> Vector2:
	var step: float = roundf(_beats / 2.0)
	return Vector2((_beats - step * 2.0) * 60.0 / bpm, step)


## What the session asks a club, whichever it is.
func title() -> String:
	return TITLE


## How many of the guests, the first ones, dance.
func dancing() -> int:
	return DANCING


## Where the player dances with somebody.
func middle() -> Vector3:
	return global_transform * Vector3(1.0, 0.0, 1.35)


func at_door(here: Vector3) -> bool:
	return Vector2(here.x - DOOR.x, here.z - DOOR.z).length() < 1.4


func at_bar(here: Vector3) -> bool:
	return absf(here.x - BAR.x) < 1.2 and absf(here.z - BAR.z) < 3.4


## Where one can sit down and let the day go by.
func at_rest(_here: Vector3) -> bool:
	return false


func _keep_time(delta: float) -> void:
	_beats += delta * bpm / 60.0
	if _music.playing:
		# The clock runs evenly and leans towards what is heard.
		var long: float = ClubMusic.BARS * 4.0
		var heard: float = (_music.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * bpm / 60.0
		var behind: float = wrapf(heard - _beats, -long * 0.5, long * 0.5)
		_beats += behind if absf(behind) > 1.0 else behind * minf(delta * 4.0, 1.0)
	if _beats >= SONG_BEATS and not dancers.any(func(d: Dancer) -> bool: return d.with != null):
		_song += 1
		_start_song(_music.playing)


func _process(delta: float) -> void:
	_keep_time(delta)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_near_light.global_position = camera.global_position + Vector3.UP * 0.5 + camera.global_basis.x * 0.7
	var hit: float = exp(-fposmod(_beats, 1.0) * 3.0)
	_tiles.set_shader_parameter("beat", _beats)
	_ball.rotation.y += delta * 0.7
	for n: int in _spots.size():
		var t: float = _beats * PI / 8.0 + n * PI * 0.5
		var aim_ := Vector3(1.0 + sin(t) * 3.6, 0.0, -1.0 + cos(t * 1.31 + n) * 2.6)
		_spots[n].look_at(global_transform * aim_, Vector3.FORWARD)
		var power: float = 0.45 + 0.55 * hit if (floori(_beats) + n) % 2 == 0 else 0.35
		_spots[n].light_energy = 9.0 * power
		_beams[n].set_shader_parameter("power", power)
	for n: int in _washes.size():
		_washes[n].light_energy = 1.1 + 0.9 * hit * float((floori(_beats) + n) % 2 == 0)
	for n: int in _strips.size():
		_strips[n].emission_energy_multiplier = 1.4 + 1.6 * hit * float((floori(_beats) + n) % 2 == 0)


## What the camera sees by.
static func air() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.008, 0.015)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.40, 0.58)
	env.ambient_light_energy = 2.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	return env


# The room.

func _build_room() -> void:
	var wall: ShaderMaterial = _shaded(BRICKS)
	var half: Vector3 = ROOM * 0.5
	_block(Vector3(0.0, -0.1, 0.0), Vector3(ROOM.x, 0.2, ROOM.z), _shaded(BOARDS))
	_block(Vector3(0.0, ROOM.y + 0.1, 0.0), Vector3(ROOM.x, 0.2, ROOM.z), _paint(Color(0.02, 0.02, 0.025), 0.95))
	for side: float in [-1.0, 1.0]:
		_block(Vector3(side * (half.x + 0.1), half.y, 0.0), Vector3(0.2, ROOM.y, ROOM.z), wall)
		_block(Vector3(0.0, half.y, side * (half.z + 0.1)), Vector3(ROOM.x, ROOM.y, 0.2), wall)
	# Beams, and the pipes of the air.
	var iron: StandardMaterial3D = _paint(Color(0.09, 0.085, 0.10), 0.6)
	for n: int in 6:
		_shape(Vector3(-7.5 + n * 3.0, ROOM.y - 0.11, 0.0), Vector3(0.18, 0.22, ROOM.z), iron)
	for n: int in 2:
		var pipe: MeshInstance3D = _disc(Vector3(0.0, ROOM.y - 0.42, [-6.2, 5.2][n]), 0.2, ROOM.x, _paint(Color(0.34, 0.33, 0.36), 0.38, 0.8))
		pipe.rotation.z = PI * 0.5
		for ring: int in 9:
			var joint: MeshInstance3D = _disc(Vector3(-8.0 + ring * 2.0, ROOM.y - 0.42, [-6.2, 5.2][n]), 0.22, 0.05, iron)
			joint.rotation.z = PI * 0.5
	# Upright boards along the walls, with light behind every third.
	var board: ShaderMaterial = _shaded(PLANK)
	for n: int in 2:
		_strips.append(_glow(LAMPS[n], 2.0))
	for side: float in [-1.0, 1.0]:
		for n: int in 23:
			var z: float = -6.6 + n * 0.6
			if n % 3 == 1:
				_shape(Vector3(side * (half.x - 0.02), 2.4, z), Vector3(0.03, 3.4, 0.05), _strips[n / 3 % 2])
			elif n / 3 % 2 == 0:
				_shape(Vector3(side * (half.x - 0.04), 2.2, z), Vector3(0.08, 4.0, 0.34), board)
	for n: int in 29:
		if absf(-8.4 + n * 0.6 - DOOR.x) > 1.0 and n / 4 % 2 == 0:
			_shape(Vector3(-8.4 + n * 0.6, 2.2, half.z - 0.04), Vector3(0.34, 4.0, 0.08), board)
	# The dance floor.
	var tiles := Shader.new()
	tiles.code = TILES
	_tiles.shader = tiles
	var plane := PlaneMesh.new()
	plane.size = FLOOR.size
	var glass := MeshInstance3D.new()
	glass.mesh = plane
	glass.material_override = _tiles
	glass.position = Vector3(FLOOR.get_center().x, 0.012, FLOOR.get_center().y)
	add_child(glass)
	var brass: StandardMaterial3D = _paint(Color(0.75, 0.55, 0.28), 0.3, 1.0)
	for side: float in [-1.0, 1.0]:
		_shape(glass.position + Vector3(side * FLOOR.size.x * 0.5, 0.0, 0.0), Vector3(0.05, 0.03, FLOOR.size.y + 0.05), brass)
		_shape(glass.position + Vector3(0.0, 0.0, side * FLOOR.size.y * 0.5), Vector3(FLOOR.size.x + 0.05, 0.03, 0.05), brass)
	# The way out.
	_shape(Vector3(DOOR.x, 1.1, half.z - 0.05), Vector3(1.5, 2.2, 0.06), _paint(Color(0.30, 0.05, 0.08), 0.5))
	_shape(Vector3(DOOR.x + 0.02, 1.05, half.z - 0.1), Vector3(0.03, 0.5, 0.05), brass)
	_sign("TOKA", Vector3(DOOR.x, 2.55, half.z - 0.12), PI, 0.26, Color(0.15, 1.0, 0.35), self)


func _build_bar() -> void:
	var wood: StandardMaterial3D = _paint(Color(0.22, 0.11, 0.06), 0.35)
	var top: StandardMaterial3D = _paint(Color(0.05, 0.045, 0.05), 0.12)
	_block(Vector3(-7.2, 0.52, -1.0), Vector3(0.55, 1.04, 6.4), wood)
	_shape(Vector3(-7.15, 1.07, -1.0), Vector3(0.78, 0.06, 6.6), top)
	_shape(Vector3(-6.915, 0.95, -1.0), Vector3(0.02, 0.03, 6.4), _glow(Color(1.0, 0.45, 0.12), 2.5))
	# Shelves with light behind the bottles.
	var amber: StandardMaterial3D = _glow(Color(1.0, 0.50, 0.16), 0.55)
	_shape(Vector3(-8.88, 1.75, -1.0), Vector3(0.03, 1.5, 5.6), amber)
	var colours: Array[Color] = [Color(0.12, 0.35, 0.10), Color(0.45, 0.18, 0.04), Color(0.75, 0.75, 0.70), Color(0.55, 0.05, 0.06), Color(0.08, 0.16, 0.45)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for shelf: int in 3:
		_shape(Vector3(-8.74, 1.10 + shelf * 0.48, -1.0), Vector3(0.28, 0.03, 5.6), top)
	for n: int in colours.size():
		var bottle := CylinderMesh.new()
		bottle.top_radius = 0.033
		bottle.bottom_radius = 0.037
		bottle.height = 0.19
		bottle.radial_segments = 10
		var glass: StandardMaterial3D = _paint(colours[n], 0.08)
		glass.emission_enabled = true
		glass.emission = colours[n]
		glass.emission_energy_multiplier = 0.25
		bottle.material = glass
		var neck := CylinderMesh.new()
		neck.top_radius = 0.012
		neck.bottom_radius = 0.020
		neck.height = 0.11
		neck.radial_segments = 8
		neck.material = glass
		var necks := MultiMesh.new()
		necks.transform_format = MultiMesh.TRANSFORM_3D
		necks.mesh = neck
		necks.instance_count = 18
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = bottle
		many.instance_count = 18
		for i: int in 18:
			var place: int = i * 5 + n
			var stands := Vector3(-8.72 + rng.randf_range(-0.05, 0.05), 1.21 + (place % 3) * 0.48, -3.65 + place / 3 * 0.18)
			many.set_instance_transform(i, Transform3D(Basis.IDENTITY, stands))
			necks.set_instance_transform(i, Transform3D(Basis.IDENTITY, stands + Vector3.UP * 0.148))
		for shapes: MultiMesh in [many, necks]:
			var row := MultiMeshInstance3D.new()
			row.multimesh = shapes
			add_child(row)
	for n: int in 5:
		_stool(Vector3(-6.45, 0.0, -3.7 + n * 1.35))
	for n: int in 3:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(-7.1, 2.35, -3.0 + n * 2.0)
		lamp.light_color = Color(1.0, 0.66, 0.36)
		lamp.light_energy = 0.9
		lamp.omni_range = 3.4
		add_child(lamp)
		_shape(lamp.position + Vector3.UP * 0.05, Vector3(0.16, 0.16, 0.16), _glow(Color(1.0, 0.62, 0.30), 2.2))
		_shape(lamp.position + Vector3.UP * 1.15, Vector3(0.012, 2.0, 0.012), top)


func _build_stage() -> void:
	var dark: StandardMaterial3D = _paint(Color(0.03, 0.03, 0.035), 0.5)
	_block(Vector3(1.0, 0.225, -6.1), Vector3(6.6, 0.45, 1.8), dark)
	_block(Vector3(1.0, 0.95, -5.55), Vector3(2.2, 1.0, 0.55), dark)
	_shape(Vector3(1.0, 0.95, -5.265), Vector3(2.0, 0.05, 0.02), _strips[0])
	_shape(Vector3(1.0, 0.75, -5.265), Vector3(2.0, 0.05, 0.02), _strips[1])
	var steel: StandardMaterial3D = _paint(Color(0.45, 0.46, 0.48), 0.3, 0.9)
	for side: float in [-1.0, 1.0]:
		_disc(Vector3(1.0 + side * 0.6, 1.47, -5.55), 0.17, 0.03, steel)
		_disc(Vector3(1.0 + side * 0.6, 1.49, -5.55), 0.06, 0.03, _glow(LAMPS[1], 1.2))
		# Loudspeakers, two on each other.
		for n: int in 2:
			_block(Vector3(1.0 + side * 2.6, 1.05 + n * 1.18, -6.1), Vector3(0.95, 1.14, 0.8), dark)
			for cone: float in [-0.22, 0.30]:
				var round_: MeshInstance3D = _disc(Vector3(1.0 + side * 2.6, 1.05 + n * 1.18 + cone, -5.69), 0.30 if cone < 0.0 else 0.15, 0.03, _paint(Color(0.10, 0.10, 0.11), 0.4))
				round_.rotation.x = PI * 0.5
	_shape(Vector3(1.0, 1.52, -5.5), Vector3(0.36, 0.07, 0.34), steel)
	_sign(TITLE.to_upper(), Vector3(1.0, 3.55, -6.93), 0.0, 0.85, Color(1.0, 0.16, 0.48), self)


func _build_seats() -> void:
	var hide: StandardMaterial3D = _paint(Color(0.30, 0.04, 0.08), 0.45)
	var top: StandardMaterial3D = _paint(Color(0.05, 0.045, 0.05), 0.12)
	for n: int in 3:
		var z: float = -4.0 + n * 3.6
		_block(Vector3(8.45, 0.24, z), Vector3(0.85, 0.44, 2.6), hide)
		_shape(Vector3(8.78, 0.72, z), Vector3(0.22, 0.62, 2.6), hide)
		_disc(Vector3(7.35, 0.70, z), 0.38, 0.035, top)
		_disc(Vector3(7.35, 0.35, z), 0.035, 0.70, top)
		_disc(Vector3(7.35, 0.012, z), 0.22, 0.024, top)
		_disc(Vector3(7.35, 0.75, z), 0.035, 0.07, _glow(Color(1.0, 0.55, 0.18), 2.6))


func _build_lights() -> void:
	var steel: StandardMaterial3D = _paint(Color(0.10, 0.10, 0.11), 0.4, 0.8)
	for z: float in [-4.2, 2.2]:
		for side: float in [-0.13, 0.13]:
			_shape(Vector3(1.0, 4.18, z + side), Vector3(11.0, 0.04, 0.04), steel)
	var cone := Shader.new()
	cone.code = BEAM
	for n: int in LAMPS.size():
		var spot := SpotLight3D.new()
		spot.position = Vector3(-2.6 if n % 2 == 0 else 4.6, 4.05, -4.2 if n < 2 else 2.2)
		spot.light_color = LAMPS[n]
		spot.spot_range = 8.0
		spot.spot_angle = 19.0
		spot.shadow_enabled = n == 0
		add_child(spot)
		_spots.append(spot)
		var beam := ShaderMaterial.new()
		beam.shader = cone
		beam.set_shader_parameter("tone", LAMPS[n])
		_beams.append(beam)
		var ray := CylinderMesh.new()
		ray.top_radius = 0.06
		ray.bottom_radius = 1.45
		ray.height = 4.6
		ray.cap_top = false
		ray.cap_bottom = false
		ray.radial_segments = 40
		ray.material = beam
		var shown := MeshInstance3D.new()
		shown.mesh = ray
		shown.rotation.x = PI * 0.5
		shown.position.z = -2.3
		spot.add_child(shown)
		var can := MeshInstance3D.new()
		var tin := CylinderMesh.new()
		tin.top_radius = 0.09
		tin.bottom_radius = 0.12
		tin.height = 0.3
		tin.material = steel
		can.mesh = tin
		can.rotation.x = PI * 0.5
		can.position.z = 0.1
		spot.add_child(can)
	for n: int in 2:
		var wash := OmniLight3D.new()
		wash.position = Vector3(-2.0 + n * 6.0, 2.9, 0.4)
		wash.light_color = LAMPS[n].lerp(Color.WHITE, 0.35)
		wash.omni_range = 7.5
		add_child(wash)
		_washes.append(wash)
	_near_light = OmniLight3D.new()
	_near_light.light_color = Color(1.0, 0.84, 0.74)
	_near_light.light_energy = 0.55
	_near_light.light_specular = 0.2
	_near_light.omni_range = 4.5
	add_child(_near_light)
	for n: int in 3:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(7.6, 1.5, -4.0 + n * 3.6)
		lamp.light_color = Color(1.0, 0.52, 0.30)
		lamp.light_energy = 1.1
		lamp.omni_range = 3.6
		add_child(lamp)
	# So that faces are seen as faces.
	var key := SpotLight3D.new()
	key.position = Vector3(1.0, 4.3, 6.4)
	key.light_color = Color(1.0, 0.86, 0.72)
	key.light_energy = 2.6
	key.spot_range = 14.0
	key.spot_angle = 42.0
	add_child(key)
	key.look_at(global_transform * Vector3(1.0, 1.0, -1.5))
	var ball := SphereMesh.new()
	ball.radius = 0.34
	ball.height = 0.68
	ball.radial_segments = 22
	ball.rings = 11
	_ball = MeshInstance3D.new()
	_ball.mesh = _faceted(ball)
	_ball.material_override = _paint(Color(0.92, 0.92, 0.95), 0.08, 0.85)
	_ball.position = Vector3(1.0, 3.55, -1.0)
	add_child(_ball)
	_shape(Vector3(1.0, 4.2, -1.0), Vector3(0.015, 0.7, 0.015), steel)


## Every little mirror flat.
static func _faceted(round_: Mesh) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.create_from(round_, 0)
	tool.deindex()
	var flat: Array = tool.commit_to_arrays()
	var points: PackedVector3Array = flat[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = flat[Mesh.ARRAY_NORMAL]
	for n: int in range(0, points.size(), 3):
		var out: Vector3 = (points[n] + points[n + 1] + points[n + 2]).normalized()
		for i: int in 3:
			normals[n + i] = out
	var bare: Array = []
	bare.resize(Mesh.ARRAY_MAX)
	bare[Mesh.ARRAY_VERTEX] = points
	bare[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bare)
	return mesh


# On the pier.

## The house with the door; its door is at the origin and looks to -z.
static func front(aloud: bool) -> Node3D:
	var house := Node3D.new()
	var plaster: StandardMaterial3D = _paint(Color(0.10, 0.12, 0.20), 0.8)
	var trim: StandardMaterial3D = _paint(Color(0.62, 0.45, 0.22), 0.45, 0.6)
	# It reaches into the ground, which is not level.
	_solid(house, Vector3(0.0, 1.65, 8.6), Vector3(16.4, 6.3, 17.0), plaster)
	_box(house, Vector3(0.0, 4.88, 8.6), Vector3(16.8, 0.16, 17.4), trim)
	_box(house, Vector3(0.0, 0.12, 8.6), Vector3(16.5, 0.24, 17.1), _paint(Color(0.05, 0.05, 0.06), 0.7))
	for side: float in [-1.0, 1.0]:
		_box(house, Vector3(side * 1.05, 1.25, 0.05), Vector3(0.16, 2.5, 0.2), trim)
		_box(house, Vector3(side * 1.05, 1.25, -0.06), Vector3(0.04, 2.3, 0.03), _glow(LAMPS[0], 2.6))
		_box(house, Vector3(side * 4.7, 1.9, 0.07), Vector3(4.0, 1.5, 0.08), trim)
		var glass := QuadMesh.new()
		glass.size = Vector2(3.8, 1.3)
		var pane := MeshInstance3D.new()
		pane.mesh = glass
		pane.material_override = _shaded(PANES)
		(pane.material_override as ShaderMaterial).set_shader_parameter("seed", side * 2.0)
		pane.position = Vector3(side * 4.7, 1.9, 0.02)
		pane.rotation.y = PI
		house.add_child(pane)
		for bar: int in 4:
			_box(house, Vector3(side * 4.7 - 1.14 + bar * 0.76, 1.9, 0.0), Vector3(0.05, 1.3, 0.05), trim)
	_box(house, Vector3(0.0, 2.55, -0.45), Vector3(2.6, 0.12, 1.2), trim)
	_box(house, Vector3(0.0, 1.2, 0.08), Vector3(1.9, 2.4, 0.06), _paint(Color(0.30, 0.05, 0.08), 0.5))
	_box(house, Vector3(0.0, 1.2, 0.03), Vector3(0.025, 2.4, 0.04), _glow(Color(1.0, 0.5, 0.25), 2.5))
	_dress(house, trim)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, 2.3, -0.9)
	lamp.light_color = Color(1.0, 0.45, 0.45)
	lamp.light_energy = 1.6
	lamp.omni_range = 6.0
	house.add_child(lamp)
	if aloud:
		# Through the door one hears mostly the bass.
		var thud := AudioStreamPlayer3D.new()
		thud.stream = song(&"club_lake_house")
		thud.position = Vector3(0.0, 1.5, 1.0)
		thud.attenuation_filter_cutoff_hz = 260.0
		thud.attenuation_filter_db = -36.0
		thud.volume_db = -10.0
		thud.unit_size = 4.0
		thud.max_distance = 45.0
		thud.autoplay = true
		thud.name = "Thud"
		house.add_child(thud)
	return house


# Pieces.

static func _paint(colour: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = rough
	material.metallic = metal
	return material


static func _shaded(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


static func _glow(colour: Color, power: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = _paint(colour * 0.3, 0.6)
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = power
	return material


static func _box(to: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = material
	shown.position = at
	to.add_child(shown)
	return shown


## A box one cannot walk through.
## What makes it a place to go to: a tall front with fins of light, a canopy with bulbs, a carpet with ropes, and
## the eight lights of its name along both sides.
static func _dress(house: Node3D, trim: Material) -> void:
	var dark: StandardMaterial3D = _paint(Color(0.035, 0.035, 0.05), 0.35)
	var pink: StandardMaterial3D = _glow(LAMPS[0], 2.8)
	var blue: StandardMaterial3D = _glow(LAMPS[1], 2.8)
	var warm: StandardMaterial3D = _glow(Color(1.0, 0.66, 0.30), 3.0)
	# The tall front, higher than the roof behind it.
	_box(house, Vector3(0.0, 5.5, 0.15), Vector3(17.2, 3.4, 0.56), dark)
	_box(house, Vector3(0.0, 7.24, 0.15), Vector3(17.5, 0.12, 0.8), trim)
	_box(house, Vector3(0.0, 7.12, -0.15), Vector3(17.2, 0.05, 0.05), pink)
	_sign(TITLE.to_upper(), Vector3(0.0, 6.02, -0.16), PI, 1.75, Color(1.0, 0.16, 0.48), house)
	for side: float in [-1.0, 1.0]:
		for n: int in 4:
			var x: float = side * (7.0 + n * 0.45)
			_box(house, Vector3(x, 3.6, -0.12), Vector3(0.10, 7.0 - n * 0.7, 0.45), dark)
			_box(house, Vector3(x, 3.6, -0.36), Vector3(0.045, 6.8 - n * 0.7, 0.03), pink if n % 2 == 0 else blue)
		# Eight lights, four on each side, washing the walls.
		for n: int in 4:
			var z: float = [1.8, 4.0, 13.2, 15.4][n]
			_box(house, Vector3(side * 8.24, 2.5, z), Vector3(0.10, 3.6, 0.5), dark)
			_box(house, Vector3(side * 8.31, 2.5, z), Vector3(0.03, 3.4, 0.09), [pink, blue, warm, blue][n])
		_box(house, Vector3(side * 8.23, 4.7, 8.6), Vector3(0.05, 0.05, 17.0), pink)
		_sign(TITLE.to_upper(), Vector3(side * 8.26, 3.75, 8.6), side * PI * 0.5, 0.9, Color(1.0, 0.16, 0.48), house)
		# Posts and ropes along the carpet.
		for n: int in 3:
			_box(house, Vector3(side * 1.35, 0.48, -0.7 - n * 1.3), Vector3(0.06, 0.96, 0.06), trim)
			_box(house, Vector3(side * 1.35, 0.98, -0.7 - n * 1.3), Vector3(0.11, 0.06, 0.11), trim)
			if n < 2:
				_box(house, Vector3(side * 1.35, 0.80, -1.35 - n * 1.3), Vector3(0.045, 0.045, 1.26), _paint(Color(0.45, 0.02, 0.06), 0.8))
	# The canopy over the door, with bulbs under it.
	_box(house, Vector3(0.0, 3.05, -1.35), Vector3(5.2, 0.26, 2.9), dark)
	_box(house, Vector3(0.0, 3.05, -2.82), Vector3(5.24, 0.07, 0.03), blue)
	for side: float in [-1.0, 1.0]:
		_box(house, Vector3(side * 2.62, 3.05, -1.35), Vector3(0.03, 0.07, 2.9), blue)
	for n: int in 18:
		_box(house, Vector3(-2.1 + n % 6 * 0.84, 2.90, -0.55 - n / 6 * 0.85), Vector3(0.10, 0.06, 0.10), warm)
	_box(house, Vector3(0.0, 0.02, -1.9), Vector3(2.3, 0.05, 3.8), _paint(Color(0.42, 0.02, 0.05), 0.95))


static func _solid(to: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	_box(to, at, size, material)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	to.add_child(body)


func _shape(at: Vector3, size: Vector3, material: Material) -> void:
	_box(self, at, size, material)


func _block(at: Vector3, size: Vector3, material: Material) -> void:
	_solid(self, at, size, material)


func _disc(at: Vector3, radius: float, thick: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = thick
	mesh.radial_segments = 28
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = material
	shown.position = at
	add_child(shown)
	return shown


func _stool(at: Vector3) -> void:
	var steel: StandardMaterial3D = _paint(Color(0.5, 0.5, 0.52), 0.25, 0.9)
	_disc(at + Vector3.UP * 0.74, 0.18, 0.07, _paint(Color(0.30, 0.04, 0.08), 0.45))
	_disc(at + Vector3.UP * 0.36, 0.025, 0.72, steel)
	_disc(at + Vector3.UP * 0.012, 0.20, 0.024, steel)


## Letters of light. They face +z turned by `turned`.
static func _sign(words: String, at: Vector3, turned: float, high: float, colour: Color, to: Node3D) -> void:
	var text := TextMesh.new()
	text.text = words
	text.font_size = 64
	text.pixel_size = high / 64.0
	text.depth = 0.05
	var shown := MeshInstance3D.new()
	shown.mesh = text
	shown.material_override = _glow(colour, 2.4)
	shown.position = at
	shown.rotation.y = turned
	to.add_child(shown)
