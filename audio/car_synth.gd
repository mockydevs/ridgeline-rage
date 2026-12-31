class_name CarSynth
extends RefCounted
## Offline synthesis of the cars' sounds, used by audio/build_sounds.gd. The bikes' engines are in
## EngineSynth and are not touched by anything here.
##
## A four cylinder four stroke fires twice a turn. A loop holds some forty firings or more, and no two
## are alike: each has its own strength and moment, the four cylinders differ a little for good (their
## pipes are not of one length), and the revs wander. The tone is added up from the harmonics of the
## firing, the first the strongest. Round it lie the noises that make an engine of it: the roar of the
## intake, the ringing of the exhaust, gas rushing past the valves, valve gear and injectors ticking at
## their places on the crank and, for the diesel, the knock of each firing. All of it wraps round the
## loop, so the last sample leads back into the first.

const R: int = EngineSynth.RATE
const RATE: int = R >> 1 ## of the files: a car has nothing to say above 7 kHz
const ANCHORS: Dictionary = {
	&"petrol": [800.0, 1150.0, 1600.0, 2250.0, 3200.0, 4500.0, 6500.0],
	&"diesel": [750.0, 1080.0, 1550.0, 2200.0, 3100.0, 4500.0],
}
## fall: how fast the harmonics weaken (1 is 6 dB an octave), on and off load. exhaust, intake: body
## resonances, [Hz, gain in dB]. silencer: cut-off in Hz on load. ring: the pipe's own notes in Hz.
const ENGINES: Dictionary = {
	&"petrol": {"fall": [1.0, 1.05], "exhaust": [105.0, 6.0], "intake": [390.0, 6.0], "silencer": 1500.0,
			"ring": [240.0, 610.0]},
	&"diesel": {"fall": [1.05, 1.1], "exhaust": [80.0, 6.0], "intake": [280.0, 5.0], "silencer": 1100.0,
			"ring": [210.0, 540.0]},
}
const SECONDS: float = 2.4 ## of an engine loop, near enough for whole cycles
const HARMONICS: int = 20
const TABLE: int = 1024
const MOST_PEAK: float = 0.88 ## -1.1 dB below full scale
## The four cylinders: what each gives, how early or late it fires (share of the firing period) and the
## extra length of its pipe as seconds of delay.
const CYL_GAIN: Array[float] = [1.0, 0.92, 1.06, 0.96]
const CYL_LATE: Array[float] = [0.0, 0.006, -0.004, 0.002]
const CYL_PIPE: Array[float] = [0.0, 0.0006, 0.0013, 0.0019]


static func file_name(kind: StringName, anchor: int, on: bool) -> String:
	return "car_%s_%d_%s.wav" % [kind, int(ANCHORS[kind][anchor]), "on" if on else "off"]


static func firing_hz(rpm: float) -> float:
	return rpm / 30.0


## One seamless loop, at RATE.
static func engine_loop(kind: StringName, anchor: int, on: bool) -> PackedFloat32Array:
	var engine: Dictionary = ENGINES[kind]
	var rpm: float = ANCHORS[kind][anchor]
	var diesel: bool = kind == &"diesel"
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([kind, anchor, on])
	var cycle_seconds: float = 120.0 / rpm
	var cycles: int = maxi(roundi(SECONDS / cycle_seconds), 10)
	var length: int = 2 * roundi(cycles * cycle_seconds * RATE)
	var firings: int = cycles * 4
	var period: float = float(length) / firings
	## 0 idling, 1 at the top.
	var up: float = log(rpm / float(ANCHORS[kind][0])) / log(float(ANCHORS[kind].back()) / float(ANCHORS[kind][0]))
	var idle: float = 1.0 - smoothstep(850.0, 2400.0, rpm)

	# When each firing comes and how strong it is, low and high harmonics each by their own chance.
	var times := PackedFloat32Array()
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	var sum: float = 0.0
	var turn: float = rng.randf() * TAU
	var other: float = rng.randf() * TAU
	for k: int in firings:
		times.append(sum)
		sum += 1.0 + 0.003 * sin(TAU * 2.0 * k / firings + turn) + 0.0012 * sin(TAU * 5.0 * k / firings + other)
	for k: int in firings:
		times[k] = times[k] / sum * length + period * (CYL_LATE[k % 4] + clampf(rng.randfn(0.0, 0.006), -0.01, 0.01))
		var spread: float = 0.085 if on else 0.11
		low.append(CYL_GAIN[k % 4] * (1.0 + clampf(rng.randfn(0.0, spread), -0.15, 0.15)))
		high.append(CYL_GAIN[(k + 1) % 4] * (1.0 + clampf(rng.randfn(0.0, spread * 2.5), -0.4, 0.4)))
	# Where each sample lies: which firing it belongs to and how far through it.
	var which := PackedInt32Array()
	var through := PackedFloat32Array()
	which.resize(length)
	through.resize(length)
	var at: int = firings - 1
	for i: int in length:
		while at == firings - 1 and i >= times[0] + length:
			at = 0
		if at == firings - 1:
			if i >= times[0] and i < times[1]:
				at = 0
		else:
			while at < firings - 1 and i >= times[at + 1]:
				at += 1
		var from: float = times[at]
		var to: float = times[(at + 1) % firings]
		if to <= from:
			to += length
		var here: float = i if i >= from - period else float(i + length)
		which[i] = at
		through[i] = clampf((here - from) / (to - from), 0.0, 0.99999)

	var tables: Array[PackedFloat32Array] = _tables(engine, rpm, on, idle, rng)
	var tone := PackedFloat32Array()
	tone.resize(length)
	for i: int in length:
		var k: int = which[i]
		var u: float = through[i]
		var next: int = (k + 1) % firings
		var place: int = int(u * TABLE)
		# Towards the next firing its cylinder takes over.
		var over: float = smoothstep(0.7, 1.0, u)
		var here: int = (k % 4) * 2
		var there: int = (next % 4) * 2
		tone[i] = lerpf(tables[here][place], tables[there][place], over) * lerpf(low[k], low[next], over) \
				+ lerpf(tables[here + 1][place], tables[there + 1][place], over) * lerpf(high[k], high[next], over)
	var level: float = EngineSynth.rms(tone)
	var out: PackedFloat32Array = tone

	# The roar of the intake: a broad band that swells with each firing.
	var roar: PackedFloat32Array = EngineSynth.biquad(EngineSynth.noise(length, rng),
			EngineSynth.band_pass(520.0 if not diesel else 430.0, 0.9))
	for i: int in length:
		var swell: float = sin(PI * through[i])
		roar[i] *= (0.2 + 1.6 * swell * swell) * high[which[i]]
	_add(out, roar, level * (0.42 if on else 0.27))

	# Each blow of gas sets the exhaust ringing.
	var blow: PackedFloat32Array = EngineSynth.noise(length, rng)
	for i: int in length:
		blow[i] *= exp(-through[i] * period / (0.004 * R)) * low[which[i]]
	var ring: PackedFloat32Array = EngineSynth.biquad(blow, EngineSynth.band_pass(float(engine["ring"][0]), 3.5))
	_add(ring, EngineSynth.biquad(blow, EngineSynth.band_pass(float(engine["ring"][1]), 3.0)),
			EngineSynth.rms(ring) * 0.8)
	_add(out, ring, level * (0.4 if on else 0.36))

	# Gas rushing past the valves: hiss that comes and goes with the firings.
	var rush: PackedFloat32Array = EngineSynth.biquad(EngineSynth.noise(length, rng), EngineSynth.high_pass(1100.0, 0.7))
	rush = EngineSynth.biquad(rush, EngineSynth.low_pass(lerpf(3600.0, 5500.0, up), 0.7))
	for i: int in length:
		rush[i] *= (0.12 + 2.2 * exp(-through[i] * 4.0)) * high[which[i]]
	_add(out, rush, level * (lerpf(0.1, 0.2, up) if on else lerpf(0.09, 0.18, up)))

	# Valves closing and injectors, each at its place on the crank.
	var ticks := PackedFloat32Array()
	ticks.resize(length)
	for k: int in firings:
		var span: float = fposmod(times[(k + 1) % firings] - times[k], length)
		for place: Array in [[0.27, 0.8], [0.52, 0.6], [0.77, 0.45], [0.94, 1.0]]:
			EngineSynth._burst(ticks, times[k] + float(place[0]) * span + rng.randfn(0.0, span * 0.006),
					0.0005, float(place[1]) * rng.randf_range(0.5, 1.4), rng)
	var gear: PackedFloat32Array = EngineSynth.biquad(ticks, EngineSynth.band_pass(3300.0, 1.5))
	_add(gear, EngineSynth.biquad(ticks, EngineSynth.band_pass(1700.0, 2.0)), EngineSynth.rms(gear) * 0.6)
	_add(out, gear, level * (lerpf(0.07, 0.11, up) + 0.02 * idle + (0.0 if on else 0.01)))

	# Combustion knock of the diesel: the block rings at each firing, never twice alike.
	if diesel:
		var knock := PackedFloat32Array()
		knock.resize(length)
		for k: int in firings:
			var start: int = floori(times[k] + rng.randfn(0.0, period * 0.003))
			var force: float = low[k] * clampf(rng.randfn(1.0, 0.2), 0.5, 1.5)
			for n: int in 4:
				var hz: float = 1500.0 * pow(4000.0 / 1500.0, rng.randf())
				var decay: float = rng.randf_range(0.002, 0.005) * R
				var amp: float = force * rng.randf_range(0.5, 1.0)
				var late: int = rng.randi_range(0, int(0.0015 * R))
				var step: float = TAU * hz / R
				for i: int in int(decay * 4.0):
					knock[posmod(start + late + i, length)] += amp * exp(-i / decay) * minf(i / 8.0, 1.0) * sin(step * i)
		var share: float = lerpf(0.72, 0.24, smoothstep(750.0, 3200.0, rpm)) * (1.0 if on else 0.65)
		_add(out, knock, level * share)

	out = EngineSynth.biquad(out, EngineSynth.high_pass(18.0, 0.7))
	var loop: PackedFloat32Array = EngineSynth.halved(EngineSynth.master(out,
			EngineSynth.ON_RMS_DB if on else EngineSynth.OFF_RMS_DB))
	# The filter that halves the rate can ring a little over the rounded peaks.
	var peak: float = 0.0
	for v: float in loop:
		peak = maxf(peak, absf(v))
	if peak > MOST_PEAK:
		for i: int in loop.size():
			loop[i] *= MOST_PEAK / peak
	return _from_quiet(loop)


## The loop turned round to begin where it is nearly still, so that its join is the last place to tick.
static func _from_quiet(x: PackedFloat32Array) -> PackedFloat32Array:
	var best: int = 0
	var least: float = INF
	for i: int in x.size():
		var here: float = absf(x[i]) + absf(x[i - 1])
		if here < least:
			least = here
			best = i
	var out: PackedFloat32Array = x.slice(best)
	out.append_array(x.slice(0, best))
	return out


## One firing period of the tone: for each cylinder its low harmonics and its high ones.
static func _tables(engine: Dictionary, rpm: float, on: bool, idle: float,
		rng: RandomNumberGenerator) -> Array[PackedFloat32Array]:
	var f0: float = firing_hz(rpm)
	var fall: float = float(engine["fall"][0 if on else 1]) - 0.25 * idle
	var cut: float = float(engine["silencer"]) * (1.0 if on else 0.65) * (1.0 + 0.5 * idle)
	var amps := PackedFloat32Array()
	var phases := PackedFloat32Array()
	for n: int in range(1, HARMONICS + 1):
		var hz: float = n * f0
		var amp: float = pow(n, -fall) * _resonance(hz, engine["exhaust"], 1.0 if on else 0.6) \
				* _resonance(hz, engine["intake"], 1.0 if on else 0.4) / (1.0 + pow(hz / cut, 2.0))
		# The firing frequency leads, whatever the resonances make of the others.
		if n > 1:
			amp = minf(amp, amps[0] * 0.72)
		amps.append(amp)
		# Nearly in step, as the pulses of an exhaust are, not wholly: that would be a click.
		phases.append(-0.9 * n + rng.randf_range(-0.8, 0.8))
	var out: Array[PackedFloat32Array] = []
	for cylinder: int in 4:
		for part: int in 2:
			var table := PackedFloat32Array()
			table.resize(TABLE)
			for n: int in range(1 if part == 0 else 5, 5 if part == 0 else HARMONICS + 1):
				# The longer pipe shifts each harmonic and makes some louder, others weaker.
				var shift: float = TAU * n * f0 * CYL_PIPE[cylinder]
				var amp: float = amps[n - 1] * (1.0 + (0.3 if n > 1 else 0.06) * sin(shift + cylinder))
				var phase: float = phases[n - 1] + shift * (0.35 if n > 1 else 0.05)
				for i: int in TABLE:
					table[i] += amp * sin(TAU * n * i / TABLE + phase)
			out.append(table)
	return out


static func _resonance(hz: float, body: Array, share: float) -> float:
	var away: float = log(hz / float(body[0])) / log(2.0) # octaves
	return db_to_linear(float(body[1]) * share * exp(-away * away * 2.0))


## Adds b to a at the given rms.
static func _add(a: PackedFloat32Array, b: PackedFloat32Array, level: float) -> void:
	var gain: float = level / maxf(EngineSynth.rms(b), 1e-9)
	for i: int in a.size():
		a[i] += b[i] * gain


static func _bed(seconds: float, rng: RandomNumberGenerator, filters: Array[PackedFloat32Array]) -> PackedFloat32Array:
	var out: PackedFloat32Array = EngineSynth.noise(int(seconds * R), rng)
	for f: PackedFloat32Array in filters:
		out = EngineSynth.biquad(out, f)
	return out


## Tyres on tarmac: a low roar through the body and the hum of the tread.
static func road(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(1.6, rng, [EngineSynth.low_pass(230.0, 0.8), EngineSynth.high_pass(55.0, 0.7)])
	var low: float = EngineSynth.rms(out)
	_add(out, _bed(1.6, rng, [EngineSynth.band_pass(850.0, 1.5)]), low * 0.75)
	# Tread blocks: a few faint notes, whole numbers of turns in the loop.
	for note: Array in [[240.0, 0.16], [480.0, 0.10], [850.0, 0.07], [870.0, 0.06]]:
		var turns: int = roundi(float(note[0]) * 1.6)
		var phase: float = rng.randf() * TAU
		for i: int in out.size():
			out[i] += sin(TAU * turns * i / out.size() + phase) * low * float(note[1])
	return EngineSynth.halved(EngineSynth.master(out, -20.0))


## Rubber at the limit: resonances of the tread that sing unsteadily, in pulses, over their hiss.
static func squeal(rng: RandomNumberGenerator) -> PackedFloat32Array:
	const SECONDS_LONG: float = 2.4
	var out: PackedFloat32Array = _bed(SECONDS_LONG, rng, [EngineSynth.band_pass(830.0, 14.0)])
	var base: float = EngineSynth.rms(out)
	_add(out, _bed(SECONDS_LONG, rng, [EngineSynth.band_pass(1010.0, 16.0)]), base * 0.7)
	_add(out, _bed(SECONDS_LONG, rng, [EngineSynth.band_pass(1660.0, 14.0)]), base * 0.55)
	for voice: Array in [[815.0, 1.1], [990.0, 0.6], [1630.0, 0.45], [2450.0, 0.15]]:
		var wander: PackedFloat32Array = _wander(out.size(), 9.0, rng)
		var swell: PackedFloat32Array = _wander(out.size(), 6.0, rng)
		var phase: float = 0.0
		var total: float = 0.0
		for i: int in out.size():
			total += wander[i]
		var mean: float = total / out.size()
		# Whole turns in the loop, however the pitch wanders in between.
		var turns: float = roundf(float(voice[0]) * SECONDS_LONG)
		for i: int in out.size():
			phase += TAU * turns / out.size() * (1.0 + 0.025 * (wander[i] - mean))
			out[i] += base * float(voice[1]) * maxf(0.7 + 0.45 * swell[i], 0.05) * sin(phase + 0.4 * sin(phase * 0.5))
	var pulses: PackedFloat32Array = _wander(out.size(), 14.0, rng)
	for i: int in out.size():
		out[i] *= maxf(1.0 + 0.35 * pulses[i], 0.15)
	_add(out, _bed(SECONDS_LONG, rng, [EngineSynth.band_pass(1900.0, 0.8)]), EngineSynth.rms(out) * 0.35)
	return EngineSynth.halved(EngineSynth.master(out, -18.0))


## Before it sings the tyre murmurs: a rough groan of the tread blocks catching.
static func murmur(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(2.0, rng, [EngineSynth.band_pass(430.0, 2.5)])
	_add(out, _bed(2.0, rng, [EngineSynth.band_pass(760.0, 4.0)]), EngineSynth.rms(out) * 0.8)
	var grab: PackedFloat32Array = _wander(out.size(), 28.0, rng)
	for i: int in out.size():
		out[i] *= maxf(1.0 + 0.6 * grab[i], 0.05)
	return EngineSynth.halved(EngineSynth.master(out, -20.0))


## Chance that moves at about hz, periodic over the loop, with an rms of one.
static func _wander(length: int, hz: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var seconds: float = float(length) / R
	var out := PackedFloat32Array()
	out.resize(length)
	for turns: int in range(1, maxi(int(hz * seconds), 2)):
		var phase: float = rng.randf() * TAU
		var amp: float = rng.randf_range(0.3, 1.0)
		var held: float = 0.0
		for i: int in length:
			# A step every millisecond is far finer than anything here moves.
			if i % 32 == 0:
				held = amp * sin(TAU * turns * i / length + phase)
			out[i] += held
	var scale: float = 1.0 / maxf(EngineSynth.rms(out), 1e-9)
	for i: int in length:
		out[i] *= scale
	return out


## Sliding past the limit: the tread dragged sideways, rough and low.
static func scrub(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(1.2, rng, [EngineSynth.band_pass(520.0, 0.9)])
	var grab: PackedFloat32Array = _bed(1.2, rng, [EngineSynth.low_pass(45.0, 0.7)])
	var scale: float = 0.55 / maxf(EngineSynth.rms(grab), 1e-9)
	for i: int in out.size():
		out[i] *= maxf(1.0 + grab[i] * scale, 0.05)
	_add(out, _bed(1.2, rng, [EngineSynth.band_pass(1700.0, 1.4)]), EngineSynth.rms(out) * 0.3)
	return EngineSynth.halved(EngineSynth.master(out, -19.0))


## The turbocharger, at pitch 1: air with a faint whistle in it that comes and goes, never one note.
static func turbo(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(2.0, rng, [EngineSynth.band_pass(2150.0, 7.0)])
	var base: float = EngineSynth.rms(out)
	_add(out, _bed(2.0, rng, [EngineSynth.band_pass(2650.0, 6.0)]), base * 0.6)
	_add(out, _bed(2.0, rng, [EngineSynth.band_pass(1500.0, 1.0)]), base * 0.7)
	var breath: PackedFloat32Array = _wander(out.size(), 4.0, rng)
	for i: int in out.size():
		out[i] *= maxf(1.0 + 0.3 * breath[i], 0.3)
	return EngineSynth.halved(EngineSynth.master(out, -20.0))


## The low drumming of a closed cabin.
static func boom(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(2.0, rng, [EngineSynth.band_pass(62.0, 2.0), EngineSynth.low_pass(130.0, 0.7)])
	return EngineSynth.halved(EngineSynth.master(out, -20.0))


## The starter turning the engine against its compression, and the engine catching.
static func start(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(0.9 * R))
	var hiss: PackedFloat32Array = _bed(0.9, rng, [EngineSynth.band_pass(900.0, 0.8)])
	var whine: float = 0.0
	var pulse: float = 0.0
	for i: int in out.size():
		var t: float = float(i) / R
		var turning: float = smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.55, 0.68, t))
		# Compression strokes slow the motor down; it speeds up again between them.
		pulse += (9.0 + 3.0 * t) / R
		var press: float = pow(maxf(sin(TAU * pulse), 0.0), 2.0)
		whine += (330.0 - 90.0 * press + 80.0 * t) / R
		var gears: float = sin(TAU * whine) + 0.5 * sin(TAU * whine * 2.0) + 0.25 * sin(TAU * whine * 3.0)
		var catch: float = smoothstep(0.5, 0.62, t) * (1.0 - smoothstep(0.7, 0.9, t))
		out[i] = turning * (gears * 0.25 * (1.0 - 0.4 * press) + press * (sin(TAU * 62.0 * t) * 0.7 + hiss[i] * 1.5)) \
				+ catch * (sin(TAU * 45.0 * t) * 0.8 + sin(TAU * 90.0 * t) * 0.4 + hiss[i] * 0.8)
	var peak: float = 0.0
	for v: float in out:
		peak = maxf(peak, absf(v))
	for i: int in out.size():
		out[i] *= 0.75 / maxf(peak, 1e-9) * minf(i / 64.0, 1.0) * minf((out.size() - 1 - i) / (0.05 * R), 1.0)
	return EngineSynth.halved(out)
