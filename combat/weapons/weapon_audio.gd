class_name WeaponAudio
extends Node3D
## Procedural 3D weapon sound synthesizer & voice pool for combat/weapons/.
## Zero external .wav assets: builds and statically caches 16-bit PCM mono streams per sound kind
## so 30 NPCs share one tiny buffer set with zero disk bloat or per-shot allocations.

const SAMPLE_RATE: int = 22050
const DEFAULT_VOICES: int = 6

static var _streams: Dictionary[StringName, AudioStreamWAV] = {}

var max_voices: int = DEFAULT_VOICES
var _players: Array[AudioStreamPlayer3D] = []
var _cursor: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_ensure_pool()


func _ensure_pool() -> void:
	if not _players.is_empty():
		return
	for i: int in maxi(max_voices, 1):
		var p := AudioStreamPlayer3D.new()
		p.name = "Voice%d" % i
		p.unit_size = 6.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_players.append(p)


## Returns the cached AudioStreamWAV for `kind` (builds it once on first request).
static func stream_for(kind: StringName) -> AudioStreamWAV:
	if _streams.has(kind):
		return _streams[kind]
	var built: AudioStreamWAV = _synthesize(kind)
	_streams[kind] = built
	return built


## Maps a WeaponDef to its acoustic profile key.
static func fire_kind_for(def: WeaponDef) -> StringName:
	if def == null:
		return &"dry_fire"
	if def.id == &"pepper_spray":
		return &"pepper_hiss"
	if def.id == &"shock_baton":
		return &"shock_arc"
	if def.id == &"flare_pistol":
		return &"flare_pop"
	if def.is_suppressed:
		return &"suppressed_shot"
	match def.category:
		WeaponDef.Category.MELEE:
			return &"blade_swing" if def.is_bladed else &"blunt_swing"
		WeaponDef.Category.SIDEARM:
			return &"pistol_shot"
		WeaponDef.Category.SHOTGUN:
			return &"shotgun_boom"
		WeaponDef.Category.SMG:
			return &"smg_shot"
		WeaponDef.Category.RIFLE:
			return &"rifle_crack"
		WeaponDef.Category.MARKSMAN:
			return &"marksman_boom"
		_:
			return &"pistol_shot"


## Plays a weapon firing / swinging sound at `world_pos`, attenuated to `def.audible_radius_m`.
func play_fire(def: WeaponDef, world_pos: Vector3, volume_db: float = 0.0) -> AudioStreamPlayer3D:
	if def == null:
		return null
	var kind: StringName = fire_kind_for(def)
	var pitch: float = _rng.randf_range(0.95, 1.05)
	return play_kind(kind, world_pos, def.audible_radius_m, volume_db, pitch)


func play_dry_fire(world_pos: Vector3) -> AudioStreamPlayer3D:
	return play_kind(&"dry_fire", world_pos, 10.0, -6.0, _rng.randf_range(0.97, 1.03))


func play_reload(def: WeaponDef, world_pos: Vector3) -> AudioStreamPlayer3D:
	var kind: StringName = &"pump_rack" if def != null and def.category == WeaponDef.Category.SHOTGUN else &"reload_clack"
	return play_kind(kind, world_pos, 14.0, -4.0, _rng.randf_range(0.96, 1.04))


func play_bolt(world_pos: Vector3) -> AudioStreamPlayer3D:
	return play_kind(&"bolt_cycle", world_pos, 16.0, -4.0, _rng.randf_range(0.96, 1.04))


func play_impact(material: StringName, world_pos: Vector3) -> AudioStreamPlayer3D:
	var kind: StringName = &"impact_metal" if material == &"sheet_metal" else (&"impact_glass" if material == &"glass" else &"impact_thud")
	return play_kind(kind, world_pos, 32.0, -5.0, _rng.randf_range(0.90, 1.10))


func play_kind(kind: StringName, world_pos: Vector3, max_dist_m: float, volume_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer3D:
	if not is_inside_tree():
		return null
	_ensure_pool()
	var player: AudioStreamPlayer3D = _players[_cursor]
	_cursor = (_cursor + 1) % _players.size()
	player.stream = stream_for(kind)
	player.global_position = world_pos
	player.max_distance = maxf(max_dist_m, 4.0)
	player.unit_size = clampf(max_dist_m * 0.06, 2.5, 18.0)
	player.volume_db = volume_db
	player.pitch_scale = clampf(pitch, 0.5, 2.0)
	player.play()
	return player


static func clear_cache() -> void:
	_streams.clear()


static func cached_count() -> int:
	return _streams.size()


static func _synthesize(kind: StringName) -> AudioStreamWAV:
	var duration_s: float = 0.28
	var crack_hz: float = 180.0
	var body_hz: float = 95.0
	var noise_mix: float = 0.8
	var decay: float = 16.0
	var body_decay: float = 24.0
	var tone_gain: float = 0.45
	var lowpass: float = 0.35
	var gain: float = 0.9

	match kind:
		&"blunt_swing":
			duration_s = 0.16; crack_hz = 110.0; body_hz = 75.0; noise_mix = 0.95; decay = 22.0; tone_gain = 0.12; lowpass = 0.18; gain = 0.45
		&"blade_swing":
			duration_s = 0.14; crack_hz = 420.0; body_hz = 220.0; noise_mix = 0.92; decay = 28.0; tone_gain = 0.10; lowpass = 0.60; gain = 0.48
		&"pepper_hiss":
			duration_s = 0.34; crack_hz = 0.0; body_hz = 0.0; noise_mix = 1.0; decay = 6.0; tone_gain = 0.0; lowpass = 0.72; gain = 0.50
		&"shock_arc":
			duration_s = 0.20; crack_hz = 980.0; body_hz = 120.0; noise_mix = 0.7; decay = 18.0; tone_gain = 0.55; lowpass = 0.85; gain = 0.62
		&"flare_pop":
			duration_s = 0.52; crack_hz = 140.0; body_hz = 62.0; noise_mix = 0.82; decay = 5.5; body_decay = 14.0; tone_gain = 0.50; lowpass = 0.25; gain = 0.82
		&"suppressed_shot":
			duration_s = 0.16; crack_hz = 260.0; body_hz = 130.0; noise_mix = 0.78; decay = 32.0; body_decay = 40.0; tone_gain = 0.32; lowpass = 0.22; gain = 0.58
		&"pistol_shot":
			duration_s = 0.28; crack_hz = 220.0; body_hz = 92.0; noise_mix = 0.84; decay = 18.0; body_decay = 28.0; tone_gain = 0.48; lowpass = 0.42; gain = 0.88
		&"smg_shot":
			duration_s = 0.19; crack_hz = 240.0; body_hz = 110.0; noise_mix = 0.86; decay = 24.0; body_decay = 34.0; tone_gain = 0.42; lowpass = 0.48; gain = 0.82
		&"shotgun_boom":
			duration_s = 0.54; crack_hz = 120.0; body_hz = 52.0; noise_mix = 0.88; decay = 8.5; body_decay = 11.0; tone_gain = 0.68; lowpass = 0.30; gain = 0.96
		&"rifle_crack":
			duration_s = 0.38; crack_hz = 310.0; body_hz = 88.0; noise_mix = 0.86; decay = 13.0; body_decay = 20.0; tone_gain = 0.52; lowpass = 0.56; gain = 0.92
		&"marksman_boom":
			duration_s = 0.62; crack_hz = 210.0; body_hz = 48.0; noise_mix = 0.90; decay = 7.2; body_decay = 10.0; tone_gain = 0.66; lowpass = 0.44; gain = 0.98
		&"dry_fire":
			duration_s = 0.05; crack_hz = 1400.0; body_hz = 620.0; noise_mix = 0.45; decay = 95.0; body_decay = 110.0; tone_gain = 0.65; lowpass = 0.80; gain = 0.42
		&"reload_clack", &"bolt_cycle", &"pump_rack":
			return _synth_mech(kind)
		&"impact_metal":
			duration_s = 0.18; crack_hz = 1850.0; body_hz = 620.0; noise_mix = 0.38; decay = 18.0; body_decay = 22.0; tone_gain = 0.72; lowpass = 0.85; gain = 0.62
		&"impact_glass":
			duration_s = 0.22; crack_hz = 3200.0; body_hz = 2100.0; noise_mix = 0.72; decay = 16.0; body_decay = 20.0; tone_gain = 0.42; lowpass = 0.96; gain = 0.56
		_:
			duration_s = 0.12; crack_hz = 140.0; body_hz = 80.0; noise_mix = 0.85; decay = 30.0; body_decay = 36.0; tone_gain = 0.35; lowpass = 0.26; gain = 0.52

	var samples: int = maxi(int(duration_s * SAMPLE_RATE), 64)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(kind))
	var filtered: float = 0.0
	for i: int in samples:
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * decay)
		var body_env: float = exp(-t * body_decay)
		var attack: float = minf(t / 0.002, 1.0)
		var white: float = rng.randf_range(-1.0, 1.0)
		filtered = lerpf(filtered, white, lowpass)
		var tone: float = sin(TAU * (body_hz + crack_hz * exp(-t * 36.0)) * t) * body_env * tone_gain
		if kind == &"shock_arc":
			tone *= 0.6 + 0.4 * signf(sin(TAU * 55.0 * t))
		var sample: float = (filtered * noise_mix * env + tone) * attack * gain
		# Soft clip keeps loud booms punchy without harsh integer wrap.
		sample = clampf(sample / (1.0 + absf(sample) * 0.28), -1.0, 1.0)
		data.encode_s16(i * 2, int(round(sample * 32767.0)))
	return _wrap_wav(data)


static func _synth_mech(kind: StringName) -> AudioStreamWAV:
	var duration_s: float = 0.28 if kind == &"pump_rack" else 0.22
	var samples: int = int(duration_s * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(kind))
	var clicks := PackedFloat32Array([0.01, 0.11])
	if kind == &"pump_rack":
		clicks = PackedFloat32Array([0.01, 0.13])
	elif kind == &"bolt_cycle":
		clicks = PackedFloat32Array([0.01, 0.09, 0.16])
	for i: int in samples:
		var t: float = float(i) / float(SAMPLE_RATE)
		var out: float = 0.0
		for c_idx: int in clicks.size():
			var dt: float = t - clicks[c_idx]
			if dt >= 0.0 and dt < 0.06:
				var hz: float = 1100.0 + float(c_idx) * 260.0
				out += (rng.randf_range(-0.6, 0.6) + sin(TAU * hz * dt) * 0.5) * exp(-dt * 85.0)
		out = clampf(out * 0.55, -1.0, 1.0)
		data.encode_s16(i * 2, int(round(out * 32767.0)))
	return _wrap_wav(data)


static func _wrap_wav(pcm_s16: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm_s16
	return wav
