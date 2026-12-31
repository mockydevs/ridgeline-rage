extends SceneTree
## Renders every sound of the game into assets/audio/. All of it is synthesised here, so the files
## are our own. Run: godot --headless --path . --script res://audio/build_sounds.gd [-- <name part>]

const OUT: String = "res://assets/audio/"
const R: int = EngineSynth.RATE
## Loops low and soft enough for half the samples.
const LOW: PackedStringArray = ["amb_wind.wav", "amb_road.wav"]

var _filter: String = ""
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_filter = args[0] if args.size() > 0 else ""
	DirAccess.make_dir_recursive_absolute(OUT)
	for kind: StringName in EngineSynth.KINDS:
		for anchor: int in EngineSynth.ANCHORS.size():
			for on: bool in [true, false]:
				var name: String = EngineSynth.file_name(kind, anchor, on)
				if _wanted(name):
					_save(name, EngineSynth.engine_loop(kind, EngineSynth.ANCHORS[anchor], on,
							hash([kind, anchor, on])))
	for kind: StringName in CarSynth.ANCHORS:
		for anchor: int in CarSynth.ANCHORS[kind].size():
			for on: bool in [true, false]:
				var name: String = CarSynth.file_name(kind, anchor, on)
				if _wanted(name):
					_save_car(name, CarSynth.engine_loop(kind, anchor, on))
	for part: Array in [["car_road.wav", CarSynth.road], ["car_squeal.wav", CarSynth.squeal],
			["car_scrub.wav", CarSynth.scrub], ["car_turbo.wav", CarSynth.turbo],
			["car_murmur.wav", CarSynth.murmur],
			["car_boom.wav", CarSynth.boom], ["car_start.wav", CarSynth.start]]:
		if _wanted(part[0]):
			_rng.seed = hash(part[0])
			_save_car(part[0], (part[1] as Callable).call(_rng))
	_make("electric_motor.wav", _electric_motor)
	_make("electric_gears.wav", _electric_gears)
	_make("tyre_gravel.wav", _gravel)
	_make("tyre_dirt.wav", _dirt)
	_make("tyre_grass.wav", _grass)
	_make("tyre_mud.wav", _mud)
	_make("tyre_snow.wav", _snow)
	_make("tyre_skid.wav", _skid)
	_make("wind.wav", _wind)
	_make("chain.wav", _chain)
	_make("clunk.wav", _clunk)
	_make("thump.wav", _thump)
	_make("crash.wav", _crash)
	_make("hit.wav", _hit)
	_make("beast_snap.wav", _snap)
	_make("beast_thrash.wav", _thrash)
	_make("beast_growl.wav", _growl)
	_make("beast_hippo.wav", _hippo)
	_make("eat_crisp.wav", _eat.bind(true))
	_make("eat_soft.wav", _eat.bind(false))
	for song: StringName in ClubMusic.SONGS:
		_make(song + ".wav", ClubMusic.new().render.bind(song))
	_make("amb_wind.wav", _amb_wind)
	_make("amb_birds.wav", _amb_birds)
	_make("amb_insects.wav", _amb_insects)
	_make("amb_road.wav", _amb_road)
	_make("amb_stream.wav", _amb_stream)
	for n: int in 3:
		if _wanted("pop_%d.wav" % n):
			_rng.seed = 900 + n
			_save("pop_%d.wav" % n, _pop())
	quit()


func _wanted(name: String) -> bool:
	return _filter.is_empty() or name.contains(_filter)


func _make(name: String, source: Callable) -> void:
	if not _wanted(name):
		return
	_rng.seed = hash(name)
	_save(name, source.call())


func _save(name: String, samples: PackedFloat32Array) -> void:
	var rate: int = EngineSynth.RATE
	if name in LOW:
		samples = EngineSynth.halved(samples)
		rate >>= 1
	var error: Error = EngineSynth.save_wav(OUT + name, samples, rate)
	print("%s %.2f s %s" % [name, float(samples.size()) / R, error_string(error)])


## The sounds of the cars come at half the rate already.
func _save_car(name: String, samples: PackedFloat32Array) -> void:
	var error: Error = EngineSynth.save_wav(OUT + name, samples, CarSynth.RATE)
	print("%s %.2f s %s" % [name, float(samples.size()) / CarSynth.RATE, error_string(error)])


static func _empty(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * R))
	return out


## Adds a decaying tone, sliding from hz to hz_end, wrapped round the loop.
func _tone(into: PackedFloat32Array, at: int, hz: float, hz_end: float, decay: float, amp: float) -> void:
	var phase: float = 0.0
	var count: int = mini(int(decay * R * 5.0), into.size())
	for i: int in count:
		phase += TAU * lerpf(hz, hz_end, float(i) / count) / R
		var attack: float = minf(i / (0.002 * R), 1.0)
		into[posmod(at + i, into.size())] += amp * attack * exp(-i / (decay * R)) * sin(phase)


## Scatters grains of filtered noise: stones, clods, crumbs.
func _grains(into: PackedFloat32Array, count: int, low: float, high: float, q: float,
		seconds: float, amp: float) -> void:
	for n: int in count:
		var length: int = int(seconds * _rng.randf_range(0.5, 1.6) * R * 4.0) + 64
		var grain := _empty(float(length) / R)
		var tau: float = length / 4.0
		for i: int in grain.size():
			grain[i] = _rng.randf_range(-1.0, 1.0) * exp(-i / tau) * minf(i / 8.0, 1.0)
		var f: PackedFloat32Array = EngineSynth.band_pass(exp(_rng.randf_range(log(low), log(high))), q)
		var x1: float = 0.0
		var x2: float = 0.0
		var y1: float = 0.0
		var y2: float = 0.0
		var at: int = _rng.randi_range(0, into.size() - 1)
		# Many quiet grains and a few loud ones.
		var loud: float = amp * pow(_rng.randf(), 2.5)
		for i: int in grain.size():
			var y: float = f[0] * grain[i] + f[2] * x2 - f[3] * y1 - f[4] * y2
			x2 = x1
			x1 = grain[i]
			y2 = y1
			y1 = y
			into[(at + i) % into.size()] += y * loud


func _bed(seconds: float, filters: Array[PackedFloat32Array]) -> PackedFloat32Array:
	var out: PackedFloat32Array = EngineSynth.noise(int(seconds * R), _rng)
	for f: PackedFloat32Array in filters:
		out = EngineSynth.biquad(out, f)
	return out


## Adds b to a at the given loudness relative to 1.
static func _mix(a: PackedFloat32Array, b: PackedFloat32Array, level: float) -> void:
	var gain: float = level / maxf(EngineSynth.rms(b), 1e-9)
	for i: int in a.size():
		a[i] += b[i % b.size()] * gain


## Slow random swell, periodic over the loop.
func _swell(x: PackedFloat32Array, depth: float, waves: int) -> void:
	var p1: float = _rng.randf() * TAU
	var p2: float = _rng.randf() * TAU
	for i: int in x.size():
		var t: float = TAU * i / x.size()
		x[i] *= 1.0 + depth * 0.6 * sin(t * waves + p1) + depth * 0.4 * sin(t * (waves * 2 + 1) + p2)


func _gravel() -> PackedFloat32Array:
	var out := _empty(2.0)
	var stones := _empty(2.0)
	_grains(stones, 620, 900.0, 6500.0, 2.5, 0.004, 1.0)
	_mix(out, stones, 1.0)
	_mix(out, _bed(2.0, [EngineSynth.low_pass(320.0, 0.7), EngineSynth.high_pass(45.0, 0.7)]), 0.45)
	_mix(out, _bed(2.0, [EngineSynth.band_pass(2500.0, 0.8)]), 0.25)
	return EngineSynth.master(out, -18.0)


func _dirt() -> PackedFloat32Array:
	var out := _empty(2.0)
	var crumbs := _empty(2.0)
	_grains(crumbs, 260, 300.0, 1800.0, 1.6, 0.006, 1.0)
	_mix(out, crumbs, 0.55)
	_mix(out, _bed(2.0, [EngineSynth.low_pass(450.0, 0.9), EngineSynth.high_pass(50.0, 0.7)]), 1.0)
	_mix(out, _bed(2.0, [EngineSynth.band_pass(1500.0, 0.7)]), 0.15)
	_swell(out, 0.25, 7)
	return EngineSynth.master(out, -20.0)


func _grass() -> PackedFloat32Array:
	var out := _bed(2.0, [EngineSynth.high_pass(1200.0, 0.7), EngineSynth.low_pass(5500.0, 0.7)])
	_swell(out, 0.4, 9)
	_mix(out, _bed(2.0, [EngineSynth.low_pass(200.0, 0.7), EngineSynth.high_pass(40.0, 0.7)]), EngineSynth.rms(out) * 0.8)
	return EngineSynth.master(out, -23.0)


func _mud() -> PackedFloat32Array:
	var out := _empty(2.0)
	for n: int in 46:
		var from: float = _rng.randf_range(110.0, 420.0)
		_tone(out, _rng.randi_range(0, out.size() - 1), from, from * _rng.randf_range(1.6, 2.8),
				_rng.randf_range(0.012, 0.04), _rng.randf_range(0.2, 0.8))
	var slurp: PackedFloat32Array = _bed(2.0, [EngineSynth.band_pass(650.0, 1.4)])
	_swell(slurp, 0.7, 11)
	_mix(out, slurp, EngineSynth.rms(out) * 1.2)
	_grains(out, 180, 1200.0, 4000.0, 3.0, 0.003, 0.25)
	_mix(out, _bed(2.0, [EngineSynth.low_pass(260.0, 0.8), EngineSynth.high_pass(40.0, 0.7)]), EngineSynth.rms(out) * 0.6)
	return EngineSynth.master(out, -20.0)


func _snow() -> PackedFloat32Array:
	var out := _empty(2.0)
	_grains(out, 900, 700.0, 2600.0, 3.5, 0.005, 1.0)
	_swell(out, 0.45, 13)
	_mix(out, _bed(2.0, [EngineSynth.low_pass(500.0, 0.7), EngineSynth.high_pass(60.0, 0.7)]), EngineSynth.rms(out) * 0.6)
	return EngineSynth.master(out, -21.0)


func _skid() -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(1.5, [EngineSynth.band_pass(1100.0, 2.2)])
	_mix(out, _bed(1.5, [EngineSynth.band_pass(2600.0, 3.0)]), EngineSynth.rms(out) * 0.6)
	# Rubber catching and letting go many times a second.
	var grab: PackedFloat32Array = _bed(1.5, [EngineSynth.low_pass(60.0, 0.7)])
	var scale: float = 0.6 / maxf(EngineSynth.rms(grab), 1e-9)
	for i: int in out.size():
		out[i] *= maxf(1.0 + grab[i] * scale, 0.05)
	_grains(out, 120, 1500.0, 5000.0, 2.0, 0.003, 0.3)
	return EngineSynth.master(out, -18.0)


## Jaws shutting: bone on bone, and the water between them.
func _snap() -> PackedFloat32Array:
	var out := _empty(0.4)
	_knock(out, 0, 210.0, 0.035, 1.0, 1.0)
	_tone(out, 30, 720.0, 560.0, 0.012, 0.7)
	_tone(out, 200, 1650.0, 1300.0, 0.006, 0.4)
	var water: PackedFloat32Array = _bed(0.4, [EngineSynth.band_pass(1100.0, 0.6)])
	for i: int in out.size():
		out[i] += water[i] * 0.9 * exp(-i / (0.08 * R))
	return _shot(out, 0.9)


## A bite and the chewing after it, with the mouth shut: crisp like roasted maize, or soft like fruit.
func _eat(crisp: bool) -> PackedFloat32Array:
	var out := _empty(2.1)
	for n: int in 5:
		var part := _empty(0.16 if n == 0 else 0.13)
		if crisp:
			_grains(part, 34 if n == 0 else 16, 900.0 if n == 0 else 500.0, 5200.0 if n == 0 else 2200.0, 2.2, 0.0025, 1.0)
		else:
			_grains(part, 26 if n == 0 else 14, 350.0, 2400.0 if n == 0 else 1300.0, 1.4, 0.006, 0.8)
		_tone(part, 0, 190.0, 120.0, 0.012, 0.10)
		var loud: float = 1.0 if n == 0 else 0.42 - 0.05 * n
		var at: int = int((0.0 if n == 0 else 0.28 + 0.40 * (n - 1) + _rng.randf_range(-0.03, 0.03)) * R)
		var high: float = 0.0
		for v: float in part:
			high = maxf(high, absf(v))
		for i: int in part.size():
			var u: float = float(i) / part.size()
			out[at + i] += part[i] / maxf(high, 1e-6) * loud * smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.55, 1.0, u))
	return _shot(out, 0.7)


## A heavy body beating the water.
func _thrash() -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(3.0, [EngineSynth.low_pass(1500.0, 0.6), EngineSynth.high_pass(120.0, 0.7)])
	for i: int in out.size():
		var t: float = float(i) / R
		out[i] *= 0.35 + pow(absf(sin(PI * t * 2.0 + 0.5 * sin(TAU * t / 3.0))), 3.0) * 1.4
	for n: int in 9:
		_tone(out, _rng.randi_range(0, out.size() - 1), _rng.randf_range(80.0, 120.0), 50.0, 0.07, EngineSynth.rms(out) * 3.0)
	_grains(out, 420, 500.0, 3800.0, 3.0, 0.008, EngineSynth.rms(out) * 9.0)
	return EngineSynth.master(out, -17.0)


## Low enough to be felt: a rattle of pulses in a long throat.
func _growl() -> PackedFloat32Array:
	var out := _empty(1.9)
	var phase: float = 0.0
	for i: int in out.size():
		var t: float = float(i) / R
		phase += (31.0 + 9.0 * sin(t * 2.2) + _rng.randf_range(-3.0, 3.0)) / R
		var pulse: float = exp(-fposmod(phase, 1.0) * 7.0)
		out[i] = pulse * (0.6 + _rng.randf_range(-0.5, 0.5)) * smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(1.2, 1.9, t))
	var throat: PackedFloat32Array = EngineSynth.biquad(out, EngineSynth.band_pass(170.0, 1.6))
	var breath: PackedFloat32Array = EngineSynth.biquad(out, EngineSynth.band_pass(620.0, 1.2))
	for i: int in out.size():
		out[i] = throat[i] + breath[i] * 0.45
	return _shot(out, 0.9)


## The honk of a hippo and the grunts after it.
func _hippo() -> PackedFloat32Array:
	var out := _empty(2.6)
	for call_: Array in [[0.0, 0.75, 128.0, 1.0], [0.92, 0.26, 96.0, 0.8], [1.28, 0.24, 92.0, 0.7], [1.62, 0.24, 88.0, 0.55], [1.96, 0.26, 82.0, 0.4]]:
		var phase: float = 0.0
		var from: int = int(float(call_[0]) * R)
		var count: int = int(float(call_[1]) * R)
		for i: int in count:
			var u: float = float(i) / count
			phase += float(call_[2]) * (1.0 + 0.18 * sin(PI * u)) * _rng.randf_range(0.93, 1.07) / R
			var saw: float = 1.0 - 2.0 * fposmod(phase, 1.0)
			out[from + i] += (saw + _rng.randf_range(-0.35, 0.35)) * sin(PI * pow(u, 0.6)) * float(call_[3])
	var low: PackedFloat32Array = EngineSynth.biquad(out, EngineSynth.band_pass(240.0, 1.4))
	var nose: PackedFloat32Array = EngineSynth.biquad(out, EngineSynth.band_pass(760.0, 2.2))
	for i: int in out.size():
		out[i] = low[i] + nose[i] * 0.5
	return _shot(out, 0.9)


func _wind() -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(4.0, [EngineSynth.low_pass(380.0, 0.6), EngineSynth.high_pass(70.0, 0.7)])
	_mix(out, _bed(4.0, [EngineSynth.band_pass(850.0, 0.8)]), EngineSynth.rms(out) * 0.45)
	_swell(out, 0.35, 5)
	return EngineSynth.master(out, -19.0)


func _chain() -> PackedFloat32Array:
	var out := _empty(1.5)
	for n: int in 34:
		var at: int = int((n + _rng.randf_range(-0.45, 0.45)) * out.size() / 34.0)
		var amp: float = _rng.randf_range(0.2, 1.0)
		for hit: int in _rng.randi_range(1, 3):
			var when: int = at + hit * _rng.randi_range(90, 300)
			_tone(out, when, _rng.randf_range(2100.0, 2400.0), 2200.0, 0.006, amp)
			_tone(out, when, _rng.randf_range(3500.0, 4100.0), 3700.0, 0.004, amp * 0.6)
			_tone(out, when, 640.0, 600.0, 0.008, amp * 0.5)
			amp *= 0.5
	_grains(out, 110, 1800.0, 5200.0, 2.0, 0.002, 0.3)
	return EngineSynth.master(out, -24.0)


## One-shots must start and end at silence.
static func _shot(x: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var high: float = 0.0
	for v: float in x:
		high = maxf(high, absf(v))
	var fade: int = int(0.04 * R)
	for i: int in x.size():
		x[i] *= peak / maxf(high, 1e-9) * minf(i / 32.0, 1.0) * minf(float(x.size() - 1 - i) / fade, 1.0)
	return x


func _knock(out: PackedFloat32Array, at: int, hz: float, decay: float, amp: float, click: float) -> void:
	_tone(out, at, hz, hz * 0.8, decay, amp)
	for i: int in mini(int(0.02 * R), out.size() - at):
		out[at + i] += _rng.randf_range(-1.0, 1.0) * click * exp(-i / (0.004 * R))


func _clunk() -> PackedFloat32Array:
	var out := _empty(0.35)
	_knock(out, 0, 140.0, 0.05, 1.0, 0.7)
	_tone(out, 0, 430.0, 400.0, 0.03, 0.6)
	_tone(out, 40, 1130.0, 1100.0, 0.02, 0.3)
	return _shot(EngineSynth.biquad(out, EngineSynth.low_pass(3000.0, 0.7)), 0.8)


func _thump() -> PackedFloat32Array:
	var out := _empty(0.55)
	_tone(out, 0, 95.0, 48.0, 0.09, 1.0)
	_knock(out, int(0.015 * R), 190.0, 0.04, 0.4, 0.5)
	var soil: PackedFloat32Array = _bed(0.55, [EngineSynth.low_pass(900.0, 0.7)])
	for i: int in out.size():
		out[i] += soil[i] * 0.8 * exp(-i / (0.07 * R))
	return _shot(out, 0.85)


func _crash() -> PackedFloat32Array:
	var out := _empty(1.6)
	var scrape: PackedFloat32Array = _bed(1.6, [EngineSynth.band_pass(1400.0, 0.9)])
	for i: int in out.size():
		var t: float = float(i) / R
		out[i] = scrape[i] * 0.5 * smoothstep(0.05, 0.2, t) * (1.0 - smoothstep(0.5, 1.3, t))
	# The bike hits, bounces and settles: each knock smaller and closer to the last.
	var amp: float = 1.0
	for at: float in [0.0, 0.21, 0.47, 0.66, 0.86, 1.0]:
		var i: int = int(at * R)
		_knock(out, i, _rng.randf_range(70.0, 120.0), 0.07, amp, amp * 0.6)
		_tone(out, i + 60, _rng.randf_range(300.0, 520.0), 300.0, 0.035, amp * 0.5) # plastic
		_tone(out, i + 90, _rng.randf_range(1500.0, 2600.0), 1500.0, 0.05, amp * 0.18) # metal
		amp *= 0.68
	return _shot(out, 0.89)


## A lump of unburnt fuel going off in the pipe.
func _pop() -> PackedFloat32Array:
	var out := _empty(0.22)
	var noise: PackedFloat32Array = _bed(0.22, [EngineSynth.low_pass(2400.0, 0.7)])
	var tau: float = _rng.randf_range(0.006, 0.016) * R
	for i: int in int(0.06 * R):
		out[i] = noise[i] * exp(-i / tau)
	var delay: int = int(_rng.randf_range(0.0042, 0.0058) * R)
	for i: int in range(delay, out.size()):
		out[i] -= out[i - delay] * 0.6
	_tone(out, 0, _rng.randf_range(100.0, 150.0), 80.0, 0.02, 0.5)
	return _shot(out, 0.7)


## Electric tones: whole numbers of hertz in a one second loop, so they join up.
func _electric_motor() -> PackedFloat32Array:
	var out := _empty(1.0)
	for partial: Array in [[388, 0.30], [776, 1.0], [779, 0.5], [1552, 0.35], [2328, 0.22], [2331, 0.15], [4656, 0.07]]:
		var phase: float = _rng.randf() * TAU
		for i: int in out.size():
			out[i] += sin(TAU * partial[0] * i / R + phase) * partial[1]
	_mix(out, _bed(1.0, [EngineSynth.band_pass(3000.0, 0.8)]), 0.08)
	return EngineSynth.master(out, -21.0)


func _electric_gears() -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(1.0, [EngineSynth.band_pass(620.0, 2.0)])
	for i: int in out.size():
		out[i] *= 1.0 + 0.8 * sin(TAU * 312 * i / R) + 0.3 * sin(TAU * 27 * i / R)
	var scale: float = 0.5 / EngineSynth.rms(out)
	for i: int in out.size():
		out[i] = out[i] * scale + 0.35 * sin(TAU * 312 * i / R) + 0.2 * sin(TAU * 624 * i / R)
	return EngineSynth.master(out, -23.0)


## A boot or a fist landing on a rider: a dull thud under the slap of riding kit.
func _hit() -> PackedFloat32Array:
	var out := _empty(0.3)
	_tone(out, 0, 135.0, 60.0, 0.045, 1.0)
	var cloth: PackedFloat32Array = _bed(0.3, [EngineSynth.band_pass(1700.0, 0.8), EngineSynth.low_pass(4000.0, 0.7)])
	var scale: float = 0.22 / maxf(EngineSynth.rms(cloth), 1e-9)
	for i: int in out.size():
		# The slap, then the rustle of the jacket settling.
		var t: float = float(i) / R
		out[i] += cloth[i] * scale * (exp(-t / 0.018) * 2.0 + 0.5 * exp(-t / 0.09) * smoothstep(0.02, 0.05, t))
	_knock(out, int(0.004 * R), 210.0, 0.02, 0.35, 0.25)
	return _shot(out, 0.8)


## Wind over open ground, gusting. The rush of riding fast is wind.wav, on the bike.
func _amb_wind() -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(9.0, [EngineSynth.low_pass(260.0, 0.6), EngineSynth.high_pass(50.0, 0.7)])
	_mix(out, _bed(9.0, [EngineSynth.band_pass(520.0, 1.6)]), EngineSynth.rms(out) * 0.35)
	_swell(out, 0.55, 2)
	return EngineSynth.master(out, -20.0)


## Three kinds of bird, each with its own phrase, calling now and then. Long, so that the ear does
## not catch it coming round again.
func _amb_birds() -> PackedFloat32Array:
	var out := _empty(20.0)
	for n: int in 13:
		var at: float = (n + _rng.randf_range(0.05, 0.8)) * 20.0 / 13.0
		var amp: float = _rng.randf_range(0.25, 1.0)
		match _rng.randi_range(0, 2):
			0: # two falling whistles
				_chirp(out, at, 0.16, 3000.0, 2500.0, 0.0, amp)
				_chirp(out, at + 0.24, 0.22, 2600.0, 2050.0, 0.0, amp)
			1: # a quick rising twitter
				for k: int in _rng.randi_range(3, 6):
					_chirp(out, at + k * 0.095, 0.06, 3300.0 + k * 130.0, 4300.0 + k * 90.0, 0.0, amp * 0.7)
			2: # one long trill
				_chirp(out, at, 0.55, 3600.0, 3350.0, 260.0, amp * 0.6)
	return EngineSynth.master(out, -25.0)


func _chirp(into: PackedFloat32Array, at: float, seconds: float, hz: float, hz_end: float,
		trill: float, amp: float) -> void:
	var phase: float = 0.0
	var count: int = int(seconds * R)
	for i: int in count:
		var t: float = float(i) / count
		phase += TAU * (lerpf(hz, hz_end, t) + trill * sin(TAU * 24.0 * i / R)) / R
		into[posmod(int(at * R) + i, into.size())] += amp * pow(sin(PI * t), 1.5) * (sin(phase) + 0.12 * sin(phase * 2.0))


## Crickets: every rate and pitch makes whole turns in the loop, so it closes by itself.
func _amb_insects() -> PackedFloat32Array:
	var out := _empty(8.0)
	for voice: Array in [[4350.0, 2.5, 42.0, 1.0], [4710.0, 1.875, 36.0, 0.6], [5180.0, 3.125, 47.0, 0.45]]:
		var shift: float = _rng.randf() * TAU
		for i: int in out.size():
			var t: float = TAU * i / R
			var gate: float = maxf(sin(t * float(voice[1]) + shift), 0.0)
			out[i] += sin(t * float(voice[0])) * gate * (0.5 + 0.5 * sin(t * float(voice[2]))) * float(voice[3])
	return EngineSynth.master(out, -26.0)


## A road some way off: tyres and engines run together into one low rise and fall.
func _amb_road() -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(11.0, [EngineSynth.low_pass(320.0, 0.7), EngineSynth.high_pass(60.0, 0.7)])
	_swell(out, 0.6, 3)
	return EngineSynth.master(out, -20.0)


## Shallow water over stones: a soft hiss with bubbles in it.
func _amb_stream() -> PackedFloat32Array:
	var out: PackedFloat32Array = _bed(7.0, [EngineSynth.band_pass(1100.0, 0.5), EngineSynth.low_pass(3200.0, 0.7)])
	var bubbles := _empty(7.0)
	for n: int in 260:
		var hz: float = _rng.randf_range(380.0, 1500.0)
		_tone(bubbles, _rng.randi_range(0, bubbles.size() - 1), hz, hz * _rng.randf_range(1.05, 1.4),
				_rng.randf_range(0.008, 0.03), _rng.randf_range(0.2, 1.0))
	_mix(out, bubbles, EngineSynth.rms(out) * 0.9)
	_swell(out, 0.15, 4)
	return EngineSynth.master(out, -21.0)
