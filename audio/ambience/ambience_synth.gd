class_name AmbienceSynth
extends RefCounted
## Pure GDScript procedural synthesis for ambient sounds of the place.
## Pre-bakes short seamless looping AudioStreamWAV buffers once so per-frame CPU cost stays tiny.
## No external recordings are used.

const SAMPLE_RATE: int = 22050


static func build_all() -> Dictionary[StringName, AudioStreamWAV]:
	return {
		&"wind": wind_loop(),
		&"birds": birds_loop(),
		&"insects": insects_loop(),
		&"road": road_loop(),
		&"stream": stream_loop(),
	}


static func wind_loop(seconds: float = 4.0) -> AudioStreamWAV:
	var n: int = roundi(seconds * float(SAMPLE_RATE))
	var fade: int = roundi(0.35 * float(SAMPLE_RATE))
	var samples := PackedFloat32Array()
	samples.resize(n + fade)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var lp1: float = 0.0
	var lp2: float = 0.0
	for i: int in samples.size():
		var t: float = float(i) / float(SAMPLE_RATE)
		var gust: float = 0.65 + 0.35 * sin(TAU * t * 0.25) * cos(TAU * t * 0.5)
		var white: float = rng.randf_range(-1.0, 1.0)
		lp1 += (white - lp1) * (0.04 + 0.03 * gust)
		lp2 += (lp1 - lp2) * 0.08
		samples[i] = lp2 * 2.1 * gust
	return to_wav(_make_seamless(samples, n, fade), SAMPLE_RATE)


static func birds_loop(seconds: float = 6.0) -> AudioStreamWAV:
	var n: int = roundi(seconds * float(SAMPLE_RATE))
	var samples := PackedFloat32Array()
	samples.resize(n)
	# Spaced highland bird chirps (frequency-modulated sine envelopes).
	var calls: Array[Array] = [
		[0.4, 0.14, 2400.0, 3100.0, 0.32],
		[0.62, 0.11, 2900.0, 2200.0, 0.24],
		[1.9, 0.22, 3300.0, 4100.0, 0.26],
		[2.2, 0.16, 3900.0, 3200.0, 0.22],
		[3.7, 0.18, 2100.0, 2800.0, 0.30],
		[4.9, 0.12, 3500.0, 4400.0, 0.24],
		[5.12, 0.13, 4200.0, 3400.0, 0.20],
	]
	for call: Array in calls:
		var start_s: float = float(call[0])
		var dur_s: float = float(call[1])
		var f0: float = float(call[2])
		var f1: float = float(call[3])
		var amp: float = float(call[4])
		var i0: int = roundi(start_s * float(SAMPLE_RATE))
		var count: int = roundi(dur_s * float(SAMPLE_RATE))
		var phase: float = 0.0
		for k: int in count:
			var idx: int = (i0 + k) % n
			var u: float = float(k) / float(maxi(count - 1, 1))
			var env: float = sin(PI * u) * (1.0 - 0.25 * u)
			var vibrato: float = sin(TAU * u * 5.0) * 140.0
			var freq: float = lerpf(f0, f1, u) + vibrato
			phase += TAU * freq / float(SAMPLE_RATE)
			samples[idx] += sin(phase) * env * amp
	return to_wav(samples, SAMPLE_RATE)


static func insects_loop(seconds: float = 4.0) -> AudioStreamWAV:
	var n: int = roundi(seconds * float(SAMPLE_RATE))
	var fade: int = roundi(0.25 * float(SAMPLE_RATE))
	var samples := PackedFloat32Array()
	samples.resize(n + fade)
	var ph1: float = 0.0
	var ph2: float = 0.0
	for i: int in samples.size():
		var t: float = float(i) / float(SAMPLE_RATE)
		# Two soft cricket/cicada carriers pulsing at slightly different rates.
		var gate1: float = maxf(sin(TAU * t * 3.0), 0.0)
		var pulse1: float = 0.5 + 0.5 * sin(TAU * t * 42.0)
		var gate2: float = maxf(sin(TAU * t * 2.25 + 1.4), 0.0)
		var pulse2: float = 0.5 + 0.5 * sin(TAU * t * 36.0)
		ph1 += TAU * 4350.0 / float(SAMPLE_RATE)
		ph2 += TAU * 5180.0 / float(SAMPLE_RATE)
		samples[i] = (sin(ph1) * gate1 * pulse1 * 0.14) + (sin(ph2) * gate2 * pulse2 * 0.10)
	return to_wav(_make_seamless(samples, n, fade), SAMPLE_RATE)


static func road_loop(seconds: float = 4.0) -> AudioStreamWAV:
	var n: int = roundi(seconds * float(SAMPLE_RATE))
	var fade: int = roundi(0.35 * float(SAMPLE_RATE))
	var samples := PackedFloat32Array()
	samples.resize(n + fade)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	var lp: float = 0.0
	var lp2: float = 0.0
	for i: int in samples.size():
		var t: float = float(i) / float(SAMPLE_RATE)
		var swell: float = 0.72 + 0.28 * sin(TAU * t * 0.5)
		var white: float = rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * 0.025
		lp2 += (lp - lp2) * 0.04
		samples[i] = lp2 * 3.0 * swell
	return to_wav(_make_seamless(samples, n, fade), SAMPLE_RATE)


static func stream_loop(seconds: float = 4.0) -> AudioStreamWAV:
	var n: int = roundi(seconds * float(SAMPLE_RATE))
	var fade: int = roundi(0.35 * float(SAMPLE_RATE))
	var samples := PackedFloat32Array()
	samples.resize(n + fade)
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	var lp: float = 0.0
	var hp_prev: float = 0.0
	var lp_mid: float = 0.0
	for i: int in samples.size():
		var t: float = float(i) / float(SAMPLE_RATE)
		var ripple: float = 0.78 + 0.22 * sin(TAU * t * 1.25)
		var white: float = rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * 0.24
		var hp: float = lp - hp_prev
		hp_prev = lp * 0.92
		lp_mid += (white - lp_mid) * 0.09
		samples[i] = (hp * 0.75 + lp_mid * 0.65) * ripple
	return to_wav(_make_seamless(samples, n, fade), SAMPLE_RATE)


static func _make_seamless(extended: PackedFloat32Array, length: int, fade: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(length)
	for i: int in length:
		out[i] = extended[i]
	for k: int in fade:
		var u: float = float(k) / float(maxi(fade, 1))
		out[k] = lerpf(extended[length + k], out[k], u)
	return out


static func to_wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i: int in samples.size():
		var s: int = clampi(roundi(clampf(samples[i], -1.0, 1.0) * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples.size()
	wav.data = data
	return wav
