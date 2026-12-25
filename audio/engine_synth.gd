class_name EngineSynth
extends RefCounted
## Offline synthesis of the game's sounds. Used by audio/build_sounds.gd, never while riding.
##
## An engine loop holds a whole number of engine cycles. Each firing puts a pressure pulse and its
## flow noise into an exhaust pipe (a delay line that reflects at the open end), then through the
## silencer. Everything, noise included, is periodic over the loop, and filters are run until they
## settle, so the last sample leads straight back into the first.

const RATE: int = 32000
## Engine speeds the loops are rendered at. The game pitches between neighbours.
const ANCHORS: Array[float] = [1400.0, 2100.0, 3100.0, 4500.0, 6500.0, 9500.0]
const KINDS: Array[StringName] = [&"single", &"small_single", &"parallel_twin", &"v_twin", &"two_stroke"]
const ON_RMS_DB: float = -16.0
const OFF_RMS_DB: float = -21.0

## fire: firing points as fractions of one cycle. revs: crank turns per cycle. pipe: metres.
## lp: silencer cut-off in Hz on throttle. thump: body resonance in Hz and its gain in dB.
const ENGINES: Dictionary = {
	&"single": {"fire": [0.0], "revs": 2, "pipe": 1.30, "lp": 2300.0, "thump": 95.0, "thump_db": 9.0},
	&"small_single": {"fire": [0.0], "revs": 2, "pipe": 0.85, "lp": 2900.0, "thump": 150.0, "thump_db": 6.0},
	# 270 degree crank: the pistons fire 270 then 450 degrees apart.
	&"parallel_twin": {"fire": [0.0, 0.375], "revs": 2, "pipe": 1.20, "lp": 2500.0, "thump": 110.0, "thump_db": 7.0},
	# 45 degree V: 315 then 405 degrees.
	&"v_twin": {"fire": [0.0, 0.4375], "revs": 2, "pipe": 1.40, "lp": 1900.0, "thump": 80.0, "thump_db": 9.0},
	&"two_stroke": {"fire": [0.0], "revs": 1, "pipe": 0.95, "lp": 4200.0, "thump": 160.0, "thump_db": 3.0},
}


static func file_name(kind: StringName, anchor: int, on: bool) -> String:
	return "engine_%s_%d_%s.wav" % [kind, int(ANCHORS[anchor]), "on" if on else "off"]


## One seamless engine loop at about rpm.
static func engine_loop(kind: StringName, rpm: float, on: bool, seed_value: int) -> PackedFloat32Array:
	var engine: Dictionary = ENGINES[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var revs: int = engine["revs"]
	var two_stroke: bool = revs == 1
	var cycle_seconds: float = 60.0 * revs / rpm
	var cycles: int = maxi(roundi(1.3 / cycle_seconds), 8)
	var length: int = roundi(cycles * cycle_seconds * RATE)
	var cycle: float = float(length) / cycles
	var degree: float = cycle / (360.0 * revs) # samples per crank degree
	var slow: float = 1.0 - smoothstep(1400.0, 4500.0, rpm) # idle is the lumpiest
	var firing: Array = engine["fire"]

	var pipes: Array[PackedFloat32Array] = []
	var mech: PackedFloat32Array = _zeros(length)
	var slap: PackedFloat32Array = _zeros(length)
	var intake: PackedFloat32Array = _zeros(length)
	var flow: PackedFloat32Array = noise(length, rng)

	for cylinder: int in firing.size():
		var exhaust: PackedFloat32Array = _zeros(length)
		for c: int in cycles:
			var jitter: float = rng.randfn(0.0, 0.6 + 2.5 * slow) * degree
			var amp: float = 1.0 + rng.randfn(0.0, (0.07 + 0.16 * slow) * (1.0 if on else 2.0))
			# A weak or missed firing now and then: off throttle, and on an idling two-stroke.
			if rng.randf() < (0.10 if not on else 0.0) + (0.12 if two_stroke else 0.03) * slow:
				amp *= 0.35
			if not on:
				amp *= 0.55
			# Offset so that the loop point falls between firings.
			var start: float = (c + 0.8 + float(firing[cylinder])) * cycle + jitter
			# Blowdown: the exhaust valve dumps the pressure, then the cylinder is pushed out.
			var rise: float = RATE * (0.0004 if on else 0.0009)
			var decay: float = RATE * (0.0012 if on else 0.0022) + (32.0 if on else 24.0) * degree
			var span: int = mini(int(rise + decay * 5.0), length)
			var first: int = floori(start)
			for i: int in span:
				var t: float = first + i - start
				if t < 0.0:
					continue
				var p: float = t / rise if t < rise else exp(-(t - rise) / decay)
				var at: int = posmod(first + i, length)
				exhaust[at] += amp * p * (1.0 + flow[at] * (0.45 if on else 0.8))
			# Valves closing, piston slap at top dead centre, then the intake stroke.
			for tick: float in ([-0.02, 0.27, 0.52] if not two_stroke else [0.3, 0.62]):
				_burst(mech, start + tick * cycle + rng.randfn(0.0, degree * 2.0), 0.0014,
						rng.randf_range(0.5, 1.0), rng)
			_burst(slap, start - 0.004 * cycle, 0.003, rng.randf_range(0.6, 1.0), rng)
			var intake_from: int = floori(start + (0.5 if not two_stroke else 0.45) * cycle)
			var intake_span: int = int(cycle * (0.25 if not two_stroke else 0.4))
			for i: int in intake_span:
				var at: int = posmod(intake_from + i, length)
				intake[at] += sin(PI * i / intake_span) * rng.randf_range(-1.0, 1.0)
		# The two cylinders have headers of slightly different length.
		var metres: float = float(engine["pipe"]) * (1.0 + 0.07 * cylinder)
		pipes.append(_pipe(exhaust, metres, -0.62 if not two_stroke else -0.5, 1800.0))

	var sum: PackedFloat32Array = pipes[0]
	for n: int in range(1, pipes.size()):
		for i: int in length:
			sum[i] += pipes[n][i]

	if two_stroke:
		# The expansion chamber rings: the "ding" of a two-stroke, stronger on the pipe.
		var ring: PackedFloat32Array = biquad(sum, band_pass(clampf(rpm * 0.16, 750.0, 1500.0), 5.0))
		var ring_gain: float = 0.6 + 1.8 * smoothstep(3500.0, 6500.0, rpm) * (1.0 if on else 0.35)
		for i: int in length:
			sum[i] += ring[i] * ring_gain

	# What leaves the pipe end is mostly the change in pressure; keep some of the pressure itself
	# for the bass. Then the silencer and the resonances of the bike around it.
	var out: PackedFloat32Array = _zeros(length)
	for i: int in length:
		out[i] = sum[i] * 0.35 + (sum[i] - sum[i - 1 if i > 0 else length - 1]) * 3.0
	var cut: float = float(engine["lp"]) * (1.0 if on else 0.55) * lerpf(0.75, 1.15, smoothstep(1400.0, 8000.0, rpm))
	out = biquad(out, low_pass(cut, 0.8))
	out = biquad(out, low_pass(cut * 1.8, 0.7))
	out = biquad(out, peaking(float(engine["thump"]), 1.1, float(engine["thump_db"]) * (1.0 if on else 0.6)))
	out = biquad(out, peaking(420.0 if not two_stroke else 900.0, 1.4, 4.0))
	out = biquad(out, high_pass(38.0, 0.7))

	mech = biquad(mech, band_pass(3400.0, 1.3))
	slap = biquad(slap, band_pass(1100.0, 2.0))
	intake = biquad(intake, band_pass(520.0, 1.1))
	var level: float = rms(out)
	var mech_gain: float = level * (0.16 if on else 0.26) / maxf(rms(mech), 1e-6)
	var slap_gain: float = level * (0.10 if on else 0.14) / maxf(rms(slap), 1e-6)
	var intake_gain: float = level * (0.22 if on else 0.07) / maxf(rms(intake), 1e-6)
	for i: int in length:
		out[i] += mech[i] * mech_gain + slap[i] * slap_gain + intake[i] * intake_gain
	return master(out, ON_RMS_DB if on else OFF_RMS_DB)


## Removes the offset, sets the loudness and rounds off the peaks so nothing clips.
static func master(x: PackedFloat32Array, target_db: float) -> PackedFloat32Array:
	var mean: float = 0.0
	for v: float in x:
		mean += v
	mean /= x.size()
	var target: float = db_to_linear(target_db)
	var out: PackedFloat32Array = x.duplicate()
	for i: int in out.size():
		out[i] -= mean
	for pass_index: int in 3:
		var scale: float = target / maxf(rms(out), 1e-9)
		for i: int in out.size():
			var v: float = out[i] * scale
			var size: float = absf(v)
			if size > 0.55:
				v = signf(v) * (0.55 + 0.34 * tanh((size - 0.55) / 0.34))
			out[i] = v
	return out


static func rms(x: PackedFloat32Array) -> float:
	var sum: float = 0.0
	for v: float in x:
		sum += v * v
	return sqrt(sum / maxf(x.size(), 1.0))


static func noise(length: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out: PackedFloat32Array = _zeros(length)
	for i: int in length:
		out[i] = rng.randf_range(-1.0, 1.0)
	return out


static func _zeros(length: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(length)
	return out


## A click of decaying noise, wrapped round the loop.
static func _burst(into: PackedFloat32Array, start: float, seconds: float, amp: float,
		rng: RandomNumberGenerator) -> void:
	var tau: float = seconds * RATE
	for i: int in int(tau * 4.0):
		var at: int = posmod(floori(start) + i, into.size())
		into[at] += amp * exp(-i / tau) * rng.randf_range(-1.0, 1.0)


## Delay line with a lossy, inverting reflection from the open end.
static func _pipe(x: PackedFloat32Array, metres: float, reflect: float, loss_hz: float) -> PackedFloat32Array:
	var length: int = x.size()
	var delay: int = maxi(roundi(2.0 * metres / 520.0 * RATE), 1) # hot gas, about 520 m/s
	var keep: float = exp(-TAU * loss_hz / RATE)
	var out: PackedFloat32Array = _zeros(length)
	var state: float = 0.0
	for turn: int in 3:
		for i: int in length:
			state = state * keep + out[posmod(i - delay, length)] * (1.0 - keep)
			out[i] = x[i] + reflect * state
	return out


## Runs a biquad over a loop until it has settled. c is [b0, b1, b2, a1, a2].
static func biquad(x: PackedFloat32Array, c: PackedFloat32Array) -> PackedFloat32Array:
	var length: int = x.size()
	var out: PackedFloat32Array = _zeros(length)
	var b0: float = c[0]
	var b1: float = c[1]
	var b2: float = c[2]
	var a1: float = c[3]
	var a2: float = c[4]
	var x1: float = 0.0
	var x2: float = 0.0
	var y1: float = 0.0
	var y2: float = 0.0
	var warm: int = mini(length, RATE / 4)
	for i: int in range(-warm, length):
		var v: float = x[i if i >= 0 else length + i]
		var y: float = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = v
		y2 = y1
		y1 = y
		if i >= 0:
			out[i] = y
	return out


static func low_pass(hz: float, q: float) -> PackedFloat32Array:
	var w: float = TAU * minf(hz, RATE * 0.45) / RATE
	var alpha: float = sin(w) / (2.0 * q)
	var c: float = cos(w)
	return _normalised((1.0 - c) * 0.5, 1.0 - c, (1.0 - c) * 0.5, 1.0 + alpha, -2.0 * c, 1.0 - alpha)


static func high_pass(hz: float, q: float) -> PackedFloat32Array:
	var w: float = TAU * hz / RATE
	var alpha: float = sin(w) / (2.0 * q)
	var c: float = cos(w)
	return _normalised((1.0 + c) * 0.5, -1.0 - c, (1.0 + c) * 0.5, 1.0 + alpha, -2.0 * c, 1.0 - alpha)


static func band_pass(hz: float, q: float) -> PackedFloat32Array:
	var w: float = TAU * minf(hz, RATE * 0.45) / RATE
	var alpha: float = sin(w) / (2.0 * q)
	return _normalised(alpha, 0.0, -alpha, 1.0 + alpha, -2.0 * cos(w), 1.0 - alpha)


static func peaking(hz: float, q: float, gain_db: float) -> PackedFloat32Array:
	var w: float = TAU * hz / RATE
	var alpha: float = sin(w) / (2.0 * q)
	var a: float = pow(10.0, gain_db / 40.0)
	return _normalised(1.0 + alpha * a, -2.0 * cos(w), 1.0 - alpha * a,
			1.0 + alpha / a, -2.0 * cos(w), 1.0 - alpha / a)


static func _normalised(b0: float, b1: float, b2: float, a0: float, a1: float, a2: float) -> PackedFloat32Array:
	return PackedFloat32Array([b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0])


## Every second sample of a loop, for sounds with nothing to hear above 7 kHz. The filter before it
## runs round the join, so the loop stays without a click.
static func halved(x: PackedFloat32Array) -> PackedFloat32Array:
	const REACH: int = 24
	var weights := PackedFloat32Array()
	var sum: float = 0.0
	for k: int in range(-REACH, REACH + 1):
		var at: float = PI * k * 0.46
		var weight: float = (1.0 if k == 0 else sin(at) / at) * (0.5 + 0.5 * cos(PI * k / (REACH + 1.0)))
		weights.append(weight)
		sum += weight
	var out := PackedFloat32Array()
	@warning_ignore("integer_division")
	out.resize(x.size() / 2)
	for i: int in out.size():
		var total: float = 0.0
		for k: int in weights.size():
			total += x[posmod(i * 2 + k - REACH, x.size())] * weights[k]
		out[i] = total / sum
	return out


static func save_wav(path: String, x: PackedFloat32Array, rate: int = RATE) -> Error:
	var data := PackedByteArray()
	data.resize(x.size() * 2)
	for i: int in x.size():
		data.encode_s16(i * 2, clampi(roundi(x[i] * 32767.0), -32767, 32767))
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + data.size())
	file.store_buffer("WAVEfmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1) # PCM
	file.store_16(1) # mono
	file.store_32(rate)
	file.store_32(rate * 2)
	file.store_16(2)
	file.store_16(16)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(data.size())
	file.store_buffer(data)
	return OK
