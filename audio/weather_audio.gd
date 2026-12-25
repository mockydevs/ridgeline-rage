class_name WeatherAudio
extends Node
## Zero-asset procedural ambient weather & shoreline audio: rain on mabati roofs, soft drizzle,
## and gentle Lake Victoria water lapping. Loops are synthesized once in 16-bit 22,050 Hz PCM and
## statically cached so runtime CPU cost stays negligible under the engine and voices.

const RATE: int = 22050
const MAX_RAIN_DB: float = -16.0
const MAX_LAKE_DB: float = -21.0
const SILENT_DB: float = -60.0

var rain_intensity: float = 0.0 ## 0..1
var under_roof: float = 0.0 ## 0 open air, 1 under mabati corrugated iron roof
var lake_near: float = 0.0 ## 0 inland, 1 right beside the shore / on a boat

var _drizzle_player: AudioStreamPlayer
var _mabati_player: AudioStreamPlayer
var _lake_player: AudioStreamPlayer

static var _cache: Dictionary = {}


func _ready() -> void:
	_drizzle_player = _make_player("DrizzleLoop", &"drizzle")
	_mabati_player = _make_player("MabatiLoop", &"mabati")
	_lake_player = _make_player("LakeLapLoop", &"lake")
	apply_mix()


func set_conditions(p_rain: float, p_under_roof: float, p_lake_near: float) -> void:
	rain_intensity = clampf(p_rain, 0.0, 1.0)
	under_roof = clampf(p_under_roof, 0.0, 1.0)
	lake_near = clampf(p_lake_near, 0.0, 1.0)
	apply_mix()


func apply_mix() -> void:
	var open_rain: float = rain_intensity * (1.0 - 0.55 * under_roof)
	var roof_rain: float = rain_intensity * under_roof
	_drive(_drizzle_player, open_rain, MAX_RAIN_DB)
	_drive(_mabati_player, roof_rain, MAX_RAIN_DB + 2.0)
	_drive(_lake_player, lake_near, MAX_LAKE_DB)


func _make_player(node_name: String, profile: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.stream = stream_for(profile)
	p.volume_db = SILENT_DB
	add_child(p)
	return p


func _drive(player: AudioStreamPlayer, level: float, peak_db: float) -> void:
	if player == null:
		return
	if level <= 0.005:
		if player.playing:
			player.stop()
		player.volume_db = SILENT_DB
		return
	player.volume_db = clampf(peak_db + linear_to_db(clampf(level, 0.001, 1.0)), SILENT_DB, peak_db)
	if not player.playing:
		player.play()


## Returns a cached seamless 16-bit mono WAV loop synthesized purely in GDScript.
static func stream_for(profile: StringName) -> AudioStreamWAV:
	if _cache.has(profile):
		return _cache[profile]
	var seconds: float = 2.5 if profile != &"lake" else 3.2
	var samples: int = int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(profile))
	var low: float = 0.0
	var mid: float = 0.0
	var last: float = 0.0
	var drop_env: float = 0.0
	for i: int in samples:
		var t: float = float(i) / float(RATE)
		var white: float = rng.randf_range(-1.0, 1.0)
		var sample: float = 0.0
		match profile:
			&"drizzle":
				low = lerpf(low, white, 0.14)
				mid = lerpf(mid, white - low, 0.45)
				sample = (mid * 0.48 + low * 0.28)
			&"mabati":
				# Steady hiss plus metallic patters on corrugated iron.
				low = lerpf(low, white, 0.20)
				if rng.randf() < 0.0085:
					drop_env = rng.randf_range(0.55, 1.0)
				drop_env *= 0.965
				var ping: float = sin(TAU * (1150.0 + float(i % 7) * 90.0) * t) * drop_env * 0.45
				sample = (white * 0.22 + low * 0.25 + ping)
			&"lake":
				# Slow rhythmic lapping envelope over band-limited surf noise.
				low = lerpf(low, white, 0.06)
				var hp: float = low - last * 0.65
				last = low
				var wave: float = 0.35 + 0.65 * (0.5 + 0.5 * sin(TAU * t / seconds * 2.0))
				sample = hp * wave * 1.15
		# Smooth loop seam fade over the last 40 ms.
		var seam: int = mini(i, samples - 1 - i)
		var fade: float = minf(float(seam) / (0.04 * RATE), 1.0)
		var pcm: int = clampi(roundi(sample * fade * 26000.0), -32767, 32767)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples
	wav.data = data
	_cache[profile] = wav
	return wav
